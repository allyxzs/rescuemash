defmodule RescueMesh.Messaging.Store do
  import Ecto.Query
  alias RescueMesh.{Repo, Messaging.Message}

  def store(packet, status \\ "pending") do
    timestamp = packet["ts"]

    with true <-
           is_integer(timestamp) and timestamp >= 0 and
             timestamp <= System.system_time(:second) + 120,
         {:ok, created_at} <- DateTime.from_unix(timestamp) do
      attrs = %{
        id: packet["id"],
        from_node: packet["from"],
        content: packet["content"],
        ttl: packet["ttl"],
        priority: Map.get(packet, "priority", "normal"),
        created_at: created_at,
        status: status
      }

      changeset = Message.changeset(%Message{}, attrs)

      case Repo.insert(changeset) do
        {:ok, message} ->
          notify()
          {:ok, message, :new}

        {:error, invalid} ->
          existing = if changeset.valid?, do: Repo.get(Message, packet["id"])

          if existing && existing.from_node == attrs.from_node &&
               existing.content == attrs.content &&
               existing.priority == attrs.priority && existing.created_at == attrs.created_at do
            {:ok, existing, :duplicate}
          else
            {:error, invalid}
          end
      end
    else
      _ -> {:error, :invalid_timestamp}
    end
  end

  def pending_messages(limit \\ 100) do
    Repo.all(
      from m in Message,
        where: m.status == "pending",
        order_by: [
          asc: fragment("CASE priority WHEN 'critical' THEN 0 WHEN 'high' THEN 1 ELSE 2 END"),
          asc: m.created_at
        ],
        limit: ^limit
    )
  end

  @statuses ["pending", "delivered", "received", "failed"]
  @priorities ["normal", "high", "critical"]

  def statuses, do: @statuses
  def priorities, do: @priorities

  def recent(limit \\ 50), do: search(limit: limit)

  @doc """
  Histórico com filtros opcionais: `:status`, `:priority`, `:query`
  (trecho do conteúdo, sem curingas) e `:limit`. Valores inválidos de
  status/prioridade são ignorados aqui; a API valida antes e responde 400.
  """
  def search(opts \\ []) do
    limit = Keyword.get(opts, :limit, 50)

    Message
    |> filter_status(Keyword.get(opts, :status))
    |> filter_priority(Keyword.get(opts, :priority))
    |> filter_query(Keyword.get(opts, :query))
    |> order_by([m], desc: m.inserted_at, desc: fragment("rowid"))
    |> limit(^limit)
    |> Repo.all()
  end

  defp filter_status(query, status) when status in @statuses,
    do: where(query, [m], m.status == ^status)

  defp filter_status(query, _), do: query

  defp filter_priority(query, priority) when priority in @priorities,
    do: where(query, [m], m.priority == ^priority)

  defp filter_priority(query, _), do: query

  defp filter_query(query, text) when is_binary(text) and text != "" do
    pattern = "%" <> escape_like(text) <> "%"
    where(query, [m], fragment("? LIKE ? ESCAPE '\\'", m.content, ^pattern))
  end

  defp filter_query(query, _), do: query

  defp escape_like(text) do
    text
    |> String.replace("\\", "\\\\")
    |> String.replace("%", "\\%")
    |> String.replace("_", "\\_")
  end

  @doc """
  Apaga mensagens encerradas (confirmadas, recebidas ou sem confirmação)
  mais antigas que `days` dias. Mensagens na fila nunca são apagadas.
  Retorna quantas foram removidas.
  """
  def purge(days) when is_integer(days) and days >= 1 do
    cutoff =
      DateTime.utc_now() |> DateTime.add(-days * 86_400, :second) |> DateTime.truncate(:second)

    {count, _} =
      Repo.delete_all(
        from m in Message,
          where: m.status in ["delivered", "received", "failed"] and m.inserted_at < ^cutoff
      )

    if count > 0, do: notify()
    {:ok, count}
  end

  def purge(_), do: {:error, :invalid_days}

  def counts do
    counts =
      Repo.all(from m in Message, group_by: m.status, select: {m.status, count(m.id)})
      |> Map.new()

    Map.merge(%{"pending" => 0, "delivered" => 0, "received" => 0, "failed" => 0}, counts)
  end

  def get(id), do: Repo.get(Message, id)

  def mark_delivered(id, node) do
    # Called serially by Gossip; the transaction keeps status and receipts together.
    Repo.transaction(fn ->
      case Repo.get(Message, id) do
        %Message{status: status, attempts: attempts} = msg
        when status in ["pending", "failed", "delivered"] and attempts > 0 ->
          delivered = Enum.uniq([node | Jason.decode!(msg.delivered_to)])

          msg
          |> Message.changeset(%{delivered_to: Jason.encode!(delivered), status: "delivered"})
          |> Repo.update!()

        _ ->
          :ignored
      end
    end)

    notify()
  end

  def record_attempt(msg) do
    msg
    |> Message.changeset(%{
      attempts: msg.attempts + 1,
      last_attempt_at: DateTime.utc_now() |> DateTime.truncate(:second)
    })
    |> Repo.update()
  end

  def fail(msg), do: msg |> Message.changeset(%{status: "failed"}) |> Repo.update()

  def retry(id) do
    case get(id) do
      %Message{status: "failed"} = msg ->
        result =
          msg
          |> Message.changeset(%{status: "pending", attempts: 0, last_attempt_at: nil})
          |> Repo.update()

        notify()
        result

      nil ->
        {:error, :not_found}

      _ ->
        {:error, :not_failed}
    end
  end

  def notify, do: Phoenix.PubSub.broadcast(RescueMesh.PubSub, "mesh:updates", :refresh)
end
