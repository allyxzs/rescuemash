defmodule RescueMeshWeb.MessageController do
  use RescueMeshWeb, :controller
  alias RescueMesh.{Mesh.Gossip, Messaging.Message, Messaging.Store}

  def index(conn, params) do
    with {:ok, limit} <- parse_limit(params, "limit", 50, 100),
         :ok <- validate_filter(params, "status", Store.statuses()),
         :ok <- validate_filter(params, "priority", Store.priorities()),
         :ok <- validate_query(params) do
      messages =
        Store.search(
          limit: limit,
          status: params["status"],
          priority: params["priority"],
          query: params["q"]
        )

      json(conn, %{messages: Enum.map(messages, &Message.public_map/1), count: length(messages)})
    else
      {:error, error} -> conn |> put_status(:bad_request) |> json(%{error: error})
    end
  end

  @doc "Exporta o histórico (com os mesmos filtros da listagem) como JSON para download."
  def export(conn, params) do
    with {:ok, limit} <- parse_limit(params, "limit", 1_000, 5_000),
         :ok <- validate_filter(params, "status", Store.statuses()),
         :ok <- validate_filter(params, "priority", Store.priorities()),
         :ok <- validate_query(params) do
      messages =
        Store.search(
          limit: limit,
          status: params["status"],
          priority: params["priority"],
          query: params["q"]
        )

      payload = %{
        app: "RescueMash",
        version: RescueMesh.version(),
        node_id: RescueMesh.NodeId.get(),
        exported_at: DateTime.utc_now() |> DateTime.truncate(:second),
        count: length(messages),
        messages: Enum.map(messages, &Message.public_map/1)
      }

      conn
      |> put_resp_header(
        "content-disposition",
        ~s(attachment; filename="rescuemash-mensagens.json")
      )
      |> json(payload)
    else
      {:error, error} -> conn |> put_status(:bad_request) |> json(%{error: error})
    end
  end

  @doc "Retenção: apaga mensagens encerradas mais antigas que N dias (nunca as da fila)."
  def purge(conn, params) do
    case params["older_than_days"] do
      days when is_integer(days) and days in 1..3_650 ->
        {:ok, removed} = Store.purge(days)
        json(conn, %{removed: removed, older_than_days: days})

      _ ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "older_than_days_must_be_1_to_3650"})
    end
  end

  def create(conn, %{"content" => content} = params) when is_binary(content) do
    case Gossip.broadcast(Map.take(params, ["content", "priority"])) do
      {:ok, message} ->
        conn
        |> put_status(:created)
        |> json(%{status: "queued", message: Message.public_map(message)})

      {:error, %Ecto.Changeset{} = changeset} ->
        errors =
          Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
            Enum.reduce(opts, msg, fn {key, value}, acc ->
              String.replace(acc, "%{#{key}}", to_string(value))
            end)
          end)

        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "invalid_message", fields: errors})

      {:error, _} ->
        conn |> put_status(:unprocessable_entity) |> json(%{error: "invalid_message"})
    end
  end

  def create(conn, _), do: conn |> put_status(:bad_request) |> json(%{error: "content_required"})

  def retry(conn, %{"id" => id}) do
    case Store.retry(id) do
      {:ok, message} -> json(conn, %{message: Message.public_map(message)})
      {:error, :not_found} -> conn |> put_status(:not_found) |> json(%{error: "not_found"})
      {:error, _} -> conn |> put_status(:conflict) |> json(%{error: "message_not_failed"})
    end
  end

  defp parse_limit(params, key, default, max) do
    case Map.get(params, key) do
      nil ->
        {:ok, default}

      value when is_binary(value) ->
        case Integer.parse(value) do
          {limit, ""} when limit in 1..max//1 -> {:ok, limit}
          _ -> {:error, "limit_must_be_1_to_#{max}"}
        end

      _ ->
        {:error, "limit_must_be_1_to_#{max}"}
    end
  end

  defp validate_filter(params, key, allowed) do
    case Map.get(params, key) do
      nil ->
        :ok

      value when is_binary(value) ->
        if value in allowed, do: :ok, else: {:error, "invalid_#{key}"}

      _ ->
        {:error, "invalid_#{key}"}
    end
  end

  defp validate_query(params) do
    case Map.get(params, "q") do
      nil -> :ok
      value when is_binary(value) and byte_size(value) <= 200 -> :ok
      _ -> {:error, "q_must_be_up_to_200_bytes"}
    end
  end
end
