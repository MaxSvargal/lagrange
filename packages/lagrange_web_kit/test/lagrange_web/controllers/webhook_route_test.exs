defmodule LagrangeWeb.WebhookRouteTest.Listed do
  @moduledoc "Signs with an HMAC of the body under the source's secret."
  @behaviour Lagrange.Webhooks.Inbound

  @impl true
  def verify(raw_body, headers, secret) do
    expected = :crypto.mac(:hmac, :sha256, secret, raw_body) |> Base.encode16(case: :lower)

    case List.keyfind(headers, "x-listed-signature", 0) do
      {_, ^expected} -> :ok
      _other -> {:error, :signature_mismatch}
    end
  end

  @impl true
  def normalize(payload), do: %{ref: payload["id"]}

  @impl true
  def idempotency_key(payload), do: payload["id"]

  @impl true
  def handle(_event), do: :ok
end

defmodule LagrangeWeb.WebhookRouteTest.SecondProduct do
  @moduledoc "A product other than the suite's fixture, listing one inbound source."
  use Lagrange.Product

  identity do
    name("Second")
    currency(:usd)
  end

  inbound do
    source(:listed, verifier: LagrangeWeb.WebhookRouteTest.Listed)
  end
end

defmodule LagrangeWeb.WebhookRouteTest do
  @moduledoc "A product receives the sources its declaration lists through the framework's route (`webhooks/FR-005`)."
  # Sync: node_global, app_env -- the product is app env and `Declaration.load!/0` writes a persistent term.
  use Lagrange.Platform.DataCase, async: false

  require Ash.Query

  alias Lagrange.Product.Declaration
  alias LagrangeWeb.WebhookRouteTest.SecondProduct

  @secret "second-product-secret"
  @parsers Plug.Parsers.init(
             parsers: [:json],
             pass: ["*/*"],
             json_decoder: Jason,
             body_reader: {LagrangeWeb.Plugs.RawBody, :read_body, []}
           )

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :product => SecondProduct,
      Lagrange.Webhooks.Inbound => [sources: %{"listed" => [secret: @secret]}]
    })

    Declaration.load!()
    on_exit(fn -> Declaration.load!() end)
  end

  defp post(source, body, headers) do
    conn =
      Enum.reduce(
        [{"content-type", "application/json"} | headers],
        Plug.Test.conn(:post, "/webhooks/#{source}", body),
        fn {name, value}, conn -> Plug.Conn.put_req_header(conn, name, value) end
      )

    conn
    |> Plug.Parsers.call(@parsers)
    |> LagrangeWeb.Test.Router.call(LagrangeWeb.Test.Router.init([]))
  end

  defp signed(body),
    do: [
      {"x-listed-signature",
       :crypto.mac(:hmac, :sha256, @secret, body) |> Base.encode16(case: :lower)}
    ]

  defp receipts(source) do
    Lagrange.Webhooks.InboundReceipt
    |> Ash.Query.filter(source == ^source)
    |> Ash.read!(authorize?: false)
  end

  @tag scenario: "webhooks/FR-005/S1"
  test "the listed source's verified event is stored once and an unlisted source is not found" do
    body = Jason.encode!(%{"id" => "evt_second"})

    assert post("listed", body, signed(body)).status == 200
    assert post("listed", body, signed(body)).status == 200
    assert [%{key: "evt_second"}] = receipts("listed")

    assert post("unlisted", body, signed(body)).status == 404
    assert receipts("unlisted") == []
  end
end
