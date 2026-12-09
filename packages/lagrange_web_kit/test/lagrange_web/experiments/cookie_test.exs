defmodule LagrangeWeb.Experiments.CookieTest do
  @moduledoc "Assignments live in one signed cookie, and a response that read one is not shared (`web-shell/FR-1953`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Plug.Conn
  import Plug.Test

  alias LagrangeWeb.Experiments

  defmodule Front do
    use LagrangeWeb.Experiments.Declaration,
      key: :front,
      version: 2,
      variants: [a: 5000, b: 5000],
      control: :a
  end

  @secret String.duplicate("k", 64)

  setup do
    with_config(:lagrange_web_kit, [{LagrangeWeb.Experiments, [declarations: [Front]]}])
  end

  defp open(conn), do: Experiments.Plug.call(%{conn | secret_key_base: @secret}, [])

  defp read(conn) do
    {conn, _variant} = Experiments.variant(conn, :front)
    send_resp(conn, 200, "")
  end

  defp decoded(conn) do
    %{recycle_cookies(conn(:get, "/"), conn) | secret_key_base: @secret}
    |> fetch_cookies(signed: ["_lg_xp"])
    |> Map.get(:cookies)
    |> Map.get("_lg_xp")
  end

  @tag scenario: "web-shell/FR-1953/S1"
  test "a first visit over HTTPS writes one cookie with the required attributes" do
    conn = conn(:get, "https://example.com/") |> open() |> read()

    assert [cookie] = get_resp_header(conn, "set-cookie")
    assert cookie =~ ~r/^_lg_xp=/
    assert cookie =~ "HttpOnly"
    assert cookie =~ "SameSite=Lax"
    assert cookie =~ "secure"
    assert cookie =~ "max-age=15552000"

    assert %{v: visitor, a: %{front: {variant, 2, false, []}}} = term = decoded(conn)
    assert Enum.sort(Map.keys(term)) == [:a, :v]
    assert {:ok, <<_::binary-size(16)>>} = Base.url_decode64(visitor, padding: false)
    assert variant in [:a, :b]
  end

  @tag scenario: "web-shell/FR-1953/S2"
  test "a tampered cookie is replaced with a new visitor id, not refused" do
    first = conn(:get, "/") |> open() |> read()
    value = first.resp_cookies["_lg_xp"].value
    {head, <<byte, tail::binary>>} = String.split_at(value, div(byte_size(value), 2))
    tampered = head <> <<if(byte == ?A, do: ?B, else: ?A)>> <> tail

    second = conn(:get, "/") |> put_req_cookie("_lg_xp", tampered) |> open() |> read()

    assert second.status == 200
    assert [_cookie] = get_resp_header(second, "set-cookie")
    assert decoded(second).v != decoded(first).v
  end

  @tag scenario: "web-shell/FR-1953/S3"
  test "stale entries are dropped and an unchanged cookie is not rewritten" do
    holding =
      %{conn(:get, "/") | secret_key_base: @secret}
      |> put_resp_cookie(
        "_lg_xp",
        %{v: "visitor", a: %{ghost: {:x, 1, false, []}, front: {:a, 1, false, []}}},
        sign: true
      )

    first = recycle_cookies(conn(:get, "/"), holding) |> open() |> read()
    assert %{v: "visitor", a: entries} = decoded(first)
    assert [front: {_variant, 2, false, []}] = Map.to_list(entries)

    second = recycle_cookies(conn(:get, "/"), first) |> open() |> read()
    assert get_resp_header(second, "set-cookie") == []
  end

  @tag scenario: "web-shell/FR-1953/S4"
  test "a response that read an assignment is private and varies by cookie" do
    reading =
      conn(:get, "/")
      |> open()
      |> put_resp_header("cache-control", "public, max-age=60")
      |> read()

    assert get_resp_header(reading, "cache-control") == ["private"]
    assert get_resp_header(reading, "vary") == ["cookie"]

    untouched = conn(:get, "/") |> send_resp(200, "")
    not_reading = conn(:get, "/") |> open() |> send_resp(200, "")
    assert not_reading.resp_headers == untouched.resp_headers
  end
end
