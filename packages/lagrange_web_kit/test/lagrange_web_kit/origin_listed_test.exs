defmodule LagrangeWebKit.OriginListedTest do
  @moduledoc "`platform/FR-334`: the live socket accepts the tenant's listed domains and refuses every other origin."
  use ExUnit.Case, async: true

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias LagrangeWebKit.Origin

  defmodule Endpoint do
    @moduledoc false
    use Phoenix.Endpoint, otp_app: :lagrange_web_kit
  end

  @domains ["shop.test", "www.shop.test", "alias.shop.test"]

  setup do
    with_config(:lagrange_web_kit, domains: @domains)

    start_supervised!(
      {Endpoint,
       url: [host: "shop.test", port: 443, scheme: "https"],
       server: false,
       secret_key_base: String.duplicate("k", 64)}
    )

    :ok
  end

  defp check(origin) do
    conn =
      Plug.Test.conn(:get, "/socket/websocket")
      |> then(&if origin, do: Plug.Conn.put_req_header(&1, "origin", origin), else: &1)

    opts = [check_origin: {Origin, :listed?, [Endpoint]}]

    conn =
      Phoenix.Socket.Transport.check_origin(conn, nil, Endpoint, opts, &Plug.Conn.send_resp/1)

    not conn.halted
  end

  describe "platform/FR-334/S1" do
    @describetag scenario: "platform/FR-334/S1"

    test "the apex, www and alias each connect" do
      for host <- @domains, do: assert(check("https://" <> host), host)
    end
  end

  describe "platform/FR-334/S2" do
    @describetag scenario: "platform/FR-334/S2"

    @tag subject: "platform/FR-334/S2"
    test "an unlisted host, an http origin, an unlisted subdomain and a hostless origin are refused" do
      for origin <- [
            "https://evil.test",
            "http://www.shop.test",
            "https://shop.shop.test",
            "https://www.shop.test:8443",
            "shop.test",
            "null"
          ] do
        refute check(origin), origin
      end
    end

    @tag subject: "platform/FR-334/S2/no-listed-domains"
    test "without domains only the endpoint's own origin connects" do
      with_config(:lagrange_web_kit, domains: [])

      assert check("https://shop.test")
      refute check("https://www.shop.test")
    end

    @tag subject: "platform/FR-334/S2/host-case"
    test "a listed host is matched without regard to case" do
      assert check("https://WWW.Shop.test")
    end
  end
end
