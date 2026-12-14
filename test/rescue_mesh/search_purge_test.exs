defmodule RescueMesh.SearchPurgeTest do
  use RescueMesh.DataCase, async: false
  import RescueMesh.DataCase
  alias RescueMesh.{Messaging.Message, Messaging.Store, Repo}

  defp store!(attrs) do
    {:ok, message, :new} = Store.store(packet(attrs), attrs["status"] || "pending")
    message
  end

  test "search filters by status, priority and content trecho" do
    store!(%{"content" => "Equipe no ponto A", "priority" => "critical"})
    store!(%{"content" => "Água no ponto B", "priority" => "normal", "status" => "received"})
    store!(%{"content" => "Equipe de volta", "priority" => "high", "status" => "received"})

    assert [%{content: "Equipe no ponto A"}] = Store.search(status: "pending")
    assert [%{priority: "high"}] = Store.search(priority: "high")
    assert length(Store.search(query: "Equipe")) == 2
    assert [%{content: "Água no ponto B"}] = Store.search(query: "ponto B", status: "received")
    assert Store.search(query: "inexistente") == []
  end

  test "search query não interpreta curingas de LIKE" do
    store!(%{"content" => "desconto de 50% hoje"})
    store!(%{"content" => "desconto de 500 hoje"})
    store!(%{"content" => "codigo_a_b"})

    assert [%{content: "desconto de 50% hoje"}] = Store.search(query: "50%")
    assert [%{content: "codigo_a_b"}] = Store.search(query: "_a_")
  end

  test "recent devolve a mais nova primeiro mesmo no mesmo segundo" do
    for i <- 1..5, do: store!(%{"content" => "msg #{i}"})

    assert Enum.map(Store.recent(5), & &1.content) == [
             "msg 5",
             "msg 4",
             "msg 3",
             "msg 2",
             "msg 1"
           ]
  end

  test "purge apaga encerradas antigas e nunca toca na fila" do
    old = DateTime.utc_now() |> DateTime.add(-40 * 86_400, :second) |> DateTime.truncate(:second)

    for status <- ["delivered", "received", "failed", "pending"] do
      msg = store!(%{"content" => "antiga #{status}", "status" => status})

      msg
      |> Ecto.Changeset.change(inserted_at: old, updated_at: old)
      |> Repo.update!()
    end

    store!(%{"content" => "recente recebida", "status" => "received"})

    assert {:ok, 3} = Store.purge(30)
    contents = Enum.map(Store.recent(10), & &1.content)
    assert "antiga pending" in contents
    assert "recente recebida" in contents
    assert {:ok, 0} = Store.purge(30)
    assert {:error, :invalid_days} = Store.purge(0)
    assert {:error, :invalid_days} = Store.purge("30")
  end

  test "public_map expõe recibos decodificados" do
    node = neighbor()
    {:ok, message} = RescueMesh.Mesh.Gossip.broadcast(%{"content" => "recibo"})
    RescueMesh.Mesh.Gossip.retry_pending()

    RescueMesh.Mesh.Gossip.handle_packet({127, 0, 0, 1}, 45678, %{
      "type" => "ack",
      "msg_id" => message.id,
      "from" => node
    })

    :sys.get_state(RescueMesh.Mesh.Gossip)
    map = Message.public_map(Store.get(message.id))
    assert map.status == "delivered"
    assert map.delivered_to == [node]
    assert map.attempts == 1
  end

  test "discovery só notifica vizinho novo ou que mudou de endereço" do
    Phoenix.PubSub.subscribe(RescueMesh.PubSub, "mesh:updates")
    id = neighbor()
    assert_receive :refresh, 500

    # hello repetido do mesmo endereço: sem nova notificação
    RescueMesh.Mesh.Discovery.observe({127, 0, 0, 1}, %{
      "type" => "hello",
      "node_id" => id,
      "port" => 45678
    })

    RescueMesh.Mesh.Discovery.get_neighbors()
    refute_receive :refresh, 200

    # mudou de porta: notifica
    RescueMesh.Mesh.Discovery.observe({127, 0, 0, 1}, %{
      "type" => "hello",
      "node_id" => id,
      "port" => 45680
    })

    assert_receive :refresh, 500
  end
end
