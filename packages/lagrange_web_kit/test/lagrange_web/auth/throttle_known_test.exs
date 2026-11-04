defmodule LagrangeWeb.Auth.ThrottleKnownTest do
  # Sync: named_process -- the throttle's counter is one named table.
  use ExUnit.Case, async: false

  import Plug.Conn
  import Plug.Test

  alias LagrangeWeb.Auth.Throttle

  @secret String.duplicate("a", 64)

  defp fresh do
    conn(:post, "/")
    |> Map.put(:secret_key_base, @secret)
    |> init_test_session(%{})
  end

  defp signed(name, value) do
    fresh()
    |> fetch_cookies()
    |> put_resp_cookie(name, value, sign: true)
    |> send_resp(200, "")
    |> Map.fetch!(:resp_cookies)
    |> Map.fetch!(name)
    |> Map.fetch!(:value)
  end

  setup do
    start_supervised!({Throttle.Counter, clean_period: :timer.minutes(1)})
    :ok
  end

  @tag scenario: "platform/FR-083/S4"
  test "a browser's old cookie is read and written back under the product's name" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :product => Lagrange.Platform.Test.NamedProduct.named("Acme")
    })

    conn =
      fresh()
      |> put_req_cookie("_axonn_known", signed("_axonn_known", ["an-earlier-address"]))
      |> Throttle.admitted("person@example.com")

    written = conn.resp_cookies["_acme_known"].value

    assert %{"_acme_known" => known} =
             fresh()
             |> put_req_cookie("_acme_known", written)
             |> fetch_cookies(signed: ["_acme_known"])
             |> Map.fetch!(:cookies)

    assert "an-earlier-address" in known
    refute Map.has_key?(conn.resp_cookies, "_axonn_known")
  end
end
