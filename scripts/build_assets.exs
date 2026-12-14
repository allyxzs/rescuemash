File.mkdir_p!("priv/static/assets")

for {package, filename} <- [
      {"phoenix", "phoenix.js"},
      {"phoenix_live_view", "phoenix_live_view.js"}
    ] do
  source = Path.join(["deps", package, "priv/static", filename])
  destination = Path.join("priv/static/assets", filename)

  # Cópia por stream: não tenta preservar permissões/dono do arquivo de
  # origem (File.cp!/2 falha com :eperm em volumes de outro dono).
  source
  |> File.stream!(64_000)
  |> Stream.into(File.stream!(destination))
  |> Stream.run()
end

IO.puts("Local LiveView assets ready; no Node/npm/CDN required.")
