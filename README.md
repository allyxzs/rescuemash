<div align="center">

<img src="docs/assets/cover.png" alt="RescueMash — rede local de nós conectados" width="820" />

# RescueMash v3
### Sua rede local. Suas mensagens. Mais perto.

**Elixir / OTP · Phoenix LiveView · SQLite · UDP · AES-256-GCM**

[![CI](https://github.com/allyxzs/rescuemash/actions/workflows/ci.yml/badge.svg)](https://github.com/allyxzs/rescuemash/actions/workflows/ci.yml)
![versão](https://img.shields.io/badge/vers%C3%A3o-3.1.0-b7fa71)
![Elixir](https://img.shields.io/badge/Elixir-1.18-4B275F)
![testes](https://img.shields.io/badge/testes-34-blue)

Comunicação distribuída entre dispositivos de uma rede local, com mensagens persistidas,
prioridade e confirmações de recebimento.

[Começar](#começar) · [Como funciona](#como-funciona) · [API](#api) · [Atualizar da v2](docs/UPGRADE-v3.md) · [Validação](STATUS.md)

<img src="docs/assets/demo.gif" alt="Sessão real da release 3.1.0: health, status, envio, busca, exportação e retenção" width="820" />

</div>

> **Experimental.** Projeto para desenvolvimento e testes. Não certificado para emergências reais; não substitui serviços oficiais. Um ACK confirma persistência em pelo menos um vizinho, não leitura humana nem entrega a toda a rede.

## O que mudou na 3.1.0

- **Dependências sem avisos de segurança**: Phoenix 1.7.26, LiveView 1.2.17, Bandit 1.16.0,
  HPAX 1.1.1 e Decimal 3.2.1 fecham os advisories que o `mix hex.audit` apontava na 3.0.0
  (incluindo um HIGH no Phoenix). O CI agora roda a auditoria a cada push.
- **Busca e filtros no histórico**: painel e API filtram por status, prioridade e trecho do
  conteúdo (`?status=delivered&priority=critical&q=ponto`), sem interpretar curingas de LIKE.
  O filtro **Confirmadas**, que faltava no painel, entrou.
- **Exportação JSON**: `GET /api/v1/messages/export` (token) ou botão **Exportar JSON** no
  painel (sessão) baixa o histórico com recibos (`delivered_to`), tentativas e metadados.
- **Retenção**: `POST /api/v1/messages/purge` e o botão **Limpar antigas** apagam mensagens
  encerradas com mais de N dias. Mensagens na fila nunca são apagadas.
- **Recibos visíveis**: a API expõe `delivered_to`/`last_attempt_at` e o painel mostra
  "confirmada por N nó(s)"; vizinhos exibem "visto há Xs".
- **Painel mais acessível**: skip link, foco visível de 3px, contador de caracteres,
  `prefers-reduced-motion` e versão lida da aplicação (fonte única no `mix.exs`).
- **Menos ruído interno**: o painel só é avisado quando um vizinho aparece, muda de endereço
  ou expira (antes: a cada hello); a fila periódica não bloqueia mais em chamada síncrona;
  o cache anti-replay poda só quando cresce; `mix assets.build` funciona em volumes de
  outro dono.

Sessão real da release (nó único, sem vizinhos — mensagens ficam na fila, como deve ser):

<img src="docs/assets/terminal.png" alt="Terminal com a sessão real: health, status, envios, busca, exportação, retenção e painel" width="820" />

| Busca, exportação e retenção | Painel verificado |
| --- | --- |
| <img src="docs/assets/api.png" alt="Chamadas reais de busca, exportação e purge" width="400" /> | <img src="docs/assets/painel.png" alt="Login, dashboard e exportação por sessão" width="400" /> |

## O que mudou na v3

| Área | Correções e melhorias |
| --- | --- |
| Compilação | Configuração de produção adicionada, dependências fixadas pelo lock e warnings corrigidos. |
| Mensagens | IDs únicos válidos, validação de conteúdo e TTL, histórico e ordenação crítica → alta → normal. |
| Entrega | Fila persistente, até três tentativas com vizinhos disponíveis, ACK no porto de origem e repetição manual. |
| Transporte | Envelope v3 com AES-256-GCM, nonce aleatório, prazo de validade e cache limitado de replays. |
| Descoberta | Ignora o próprio nó, valida porta/ID, remove vizinhos expirados e limita a tabela. |
| Painel | Layout responsivo, LiveView conectado, login, feedback honesto, filtros e histórico. |
| API | Bearer validado pelo hash SHA-256, erros 400/401/422/429, limite de requisições e JSON válido. |
| Operação | Release OTP, Docker em dois estágios, volume de dados separado e roteiro de migração. |

O nome público passa a ser **RescueMash v3**, versão `3.1.0`. Os módulos `RescueMesh` e a aplicação OTP `:rescue_mesh` permanecem para compatibilidade interna. Não é necessário renomear os diretórios de código.

## Começar

Requisitos: **Elixir 1.18 / Erlang OTP 27**, ferramentas de compilação C (`gcc`, `make`) para SQLite e acesso à internet apenas para instalar dependências. Para compilar os testes a partir das fontes, também são necessários `g++`, `cmake` e `git` (dependência `lazy_html`). Não usa Node, npm ou CDN. Os arquivos JavaScript do Phoenix são copiados das dependências locais.

Na raiz do projeto:

```bash
elixir scripts/generate_secrets.exs
set -a
. ./.env
set +a
mix setup
mix phx.server
```

Abra **http://localhost:4000**. O token de acesso está no arquivo local `.access-token`; consulte-o com `cat .access-token` e utilize-o na tela de login. A sessão dura até oito horas. O script não sobrescreve credenciais existentes, e os dois arquivos privados são ignorados pelo Git e pelo Docker.

`mix setup` instala dependências, prepara os assets locais e cria/migra o banco. Os dados ficam em `data/`. Nunca compartilhe `.env`, `.access-token` ou o diretório de dados em um repositório.

### Conectar dois dispositivos

1. Execute uma instância em cada dispositivo da mesma LAN.
2. Configure o mesmo `RESCUEMASH_NODE_SHARED_KEY` nos dois `.env`. Os tokens HTTP e `SECRET_KEY_BASE` podem ser diferentes.
3. Preserve um `node_id` distinto em cada dispositivo; não copie o diretório `data/` de um nó ativo para criar outro.
4. Permita UDP **43690** e **43691** no firewall local. Broadcast precisa estar permitido na rede.
5. Inicie os serviços e aguarde a descoberta (aproximadamente cinco segundos). Envie uma mensagem e confira o ACK no painel.

A rede local funciona sem internet **depois** da instalação. O software não cria uma rede Wi-Fi mesh física e não atravessa NAT automaticamente. Relógios dos dispositivos devem estar sincronizados (tolerância de 120 segundos).

### Docker

```bash
elixir scripts/generate_secrets.exs
# Se .env já existe, não execute novamente o comando acima.
docker compose up --build -d
```

O Compose padrão publica o painel apenas em `127.0.0.1:4000`. O volume armazena apenas `/data`, sem ocultar migrations. No modo bridge, a descoberta por broadcast entre máquinas não é garantida.

Para testes em uma LAN com **Docker no Linux**, use exclusivamente o arquivo de host networking:

```bash
docker compose -f docker-compose.lan.yml up --build -d
```

Nesse modo, HTTP também escuta nas interfaces do host. Defina `PHX_HOST` com o hostname/IP utilizado para acessar o painel. Use firewall e proxy HTTPS antes de acesso remoto; as sessões e os tokens HTTP exigem um canal protegido. Não publique o serviço diretamente na internet.

## Como funciona

1. Uma mensagem válida é salva no SQLite com estado **Na fila**.
2. A fila verifica os vizinhos a cada cinco segundos, priorizando mensagens críticas.
3. Sem vizinhos, a mensagem permanece salva e não consome tentativas.
4. Com vizinhos, o nó transmite um pacote criptografado. Há até três rodadas de envio.
5. O destinatário persiste a mensagem e devolve um ACK ao IP e à porta observados.
6. O primeiro ACK válido muda o estado para **Confirmada**. Sem ACK, a mensagem pode chegar a **Sem confirmação** e ser reenviada manualmente.

| Estado | Significado |
| --- | --- |
| Na fila (`pending`) | Salva localmente; aguarda descoberta ou ACK. |
| Confirmada (`delivered`) | Pelo menos um vizinho confirmou persistência. |
| Recebida (`received`) | Veio de outro nó e foi salva neste dispositivo. |
| Sem confirmação (`failed`) | Esgotou tentativas com vizinhos disponíveis. Não prova que ninguém recebeu. |

Mensagens repetidas são deduplicadas pelo ID persistido, inclusive após reinício. Retransmissões com nonce novo recebem outro ACK. O gossip encaminha mensagens novas até o TTL acabar; encaminhamento entre saltos é best effort. **Não há sincronização completa do histórico**, confirmação de todos os destinatários ou garantia de entrega fim a fim.

## API

Todas as rotas `/api/v1/*` exigem `Authorization: Bearer <token>`.

| Método | Rota | Resposta |
| --- | --- | --- |
| GET | `/api/v1/status` | Versão, uptime, contadores e transporte. |
| GET | `/api/v1/nodes` | Vizinhos ativos, com IP serializável. |
| GET | `/api/v1/nodes/:id` | Vizinho específico ou 404. |
| GET | `/api/v1/messages?limit=50` | Histórico recente, limite entre 1 e 100. Filtros: `status`, `priority`, `q` (trecho do conteúdo). |
| GET | `/api/v1/messages/export?limit=1000` | Download JSON do histórico filtrado (limite até 5.000), com recibos. |
| POST | `/api/v1/messages` | Persiste uma mensagem; retorna 201 com o ID. |
| POST | `/api/v1/messages/purge` | Apaga encerradas com mais de `older_than_days` dias (1–3.650); nunca apaga a fila. |
| POST | `/api/v1/messages/:id/retry` | Recoloca mensagem falhada na fila, ou 404/409. |
| GET | `/health` | Saúde do banco/migration, sem dados de mensagens e sem autenticação. |

```bash
export RESCUEMASH_TOKEN="$(cat .access-token)"
curl -sS http://localhost:4000/api/v1/messages   -H "Authorization: Bearer $RESCUEMASH_TOKEN"   -H 'Content-Type: application/json'   -d '{"content":"Equipe reunida no ponto A.","priority":"high"}'
unset RESCUEMASH_TOKEN
```

Conteúdo de 1 a 2.000 caracteres; prioridades `normal`, `high`, `critical`. Filtros inválidos respondem `400`. Cada mensagem traz `delivered_to` (nós que confirmaram) e `last_attempt_at`. A API responde `422` para mensagem inválida e `429` com `Retry-After: 60` ao exceder 120 requisições/minuto por IP. O login permite dez tentativas/minuto por IP. O painel limita envios/repetições a 120/minuto por instância. Os limites são locais e se reiniciam com o processo.

## Configuração

| Variável | Uso |
| --- | --- |
| `SECRET_KEY_BASE` | Segredo de pelo menos 64 bytes para sessões Phoenix. |
| `RESCUEMASH_API_TOKEN_HASH` | SHA-256 hexadecimal minúsculo do token HTTP. |
| `RESCUEMASH_NODE_SHARED_KEY` | Base64 de 32 bytes aleatórios, compartilhada entre os nós confiáveis. |
| `DATA_DIR` | Diretório do SQLite e do ID local; padrão `data`. |
| `PORT` | Porta HTTP; padrão `4000`. |
| `PHX_HOST` | Host/IP utilizado para abrir o painel; padrão `localhost`. |
| `MESH_PORT` | Porta UDP de mensagens; padrão `43690`. |
| `DISCOVERY_PORT` | Porta UDP de broadcast; padrão `43691`. |
| `MESH_BROADCAST_ADDRESS` | Endereço de broadcast IPv4; padrão `255.255.255.255`. |

Os nomes antigos `RESCUEMESH_API_TOKEN_HASH` e `RESCUEMESH_NODE_SHARED_KEY` ainda são aceitos, mas seus **formatos devem seguir as regras da v3**. Em produção, variáveis ausentes ou inválidas impedem a inicialização. Em desenvolvimento sem configuração, o painel fica sem acesso e a chave mesh efêmera isola a instância.

## Desenvolvimento e validação

```bash
mix deps.get --check-locked
mix hex.audit
mix format --check-formatted
mix compile --warnings-as-errors
mix assets.build
mix test --warnings-as-errors
MIX_ENV=prod mix compile --warnings-as-errors
MIX_ENV=prod mix release
python3 scripts/smoke_two_nodes.py
```

Consulte [STATUS.md](STATUS.md) para os resultados efetivamente executados, [CHANGELOG.md](CHANGELOG.md) para as alterações e [SECURITY.md](SECURITY.md) para o modelo de confiança. O workflow também verifica o build Docker no GitHub Actions.

## Organização

- `lib/rescue_mesh/mesh/`: descoberta, envelope criptográfico, sockets e gossip.
- `lib/rescue_mesh/messaging/`: persistência, estados e fila.
- `lib/rescue_mesh_web/`: painel LiveView, login e API.
- `priv/repo/migrations/`: migrations incrementais, preservando a migration da v2.
- `priv/static/`: CSS, ícone e inicialização do LiveView.
- `test/`: testes reais de persistência, API, autenticação, painel e UDP.
- `docs/UPGRADE-v3.md`: migração com backup e preservação da identidade do nó.
