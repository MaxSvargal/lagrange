defmodule LagrangeWeb.Experiments.PlugTest do
  @moduledoc "A browser's variant over requests that carry the previous response's cookie (`web-shell/FR-1951`, `web-shell/FR-1952`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Plug.Conn
  import Plug.Test

  alias LagrangeWeb.Experiments
  alias LagrangeWeb.Experiments.Bucket

  defmodule Front do
    use LagrangeWeb.Experiments.Declaration,
      key: :front,
      variants: [a: 5000, b: 5000],
      control: :a
  end

  defmodule FrontReweighted do
    use LagrangeWeb.Experiments.Declaration,
      key: :front,
      variants: [a: 1000, b: 9000],
      control: :a
  end

  defmodule FrontBumped do
    use LagrangeWeb.Experiments.Declaration,
      key: :front,
      version: 2,
      variants: [a: 1000, b: 9000],
      control: :a
  end

  @secret String.duplicate("k", 64)
  @googlebot "Mozilla/5.0 (compatible; Googlebot/2.1;)"

  defp declare(modules),
    do: with_config(:lagrange_web_kit, [{LagrangeWeb.Experiments, [declarations: modules]}])

  defp open(path, previous \\ nil, user_agent \\ "Mozilla/5.0") do
    conn = conn(:get, path)
    conn = if previous, do: recycle_cookies(conn, previous), else: conn

    %{put_req_header(conn, "user-agent", user_agent) | secret_key_base: @secret}
    |> Experiments.Plug.call([])
  end

  defp read(conn, key) do
    {conn, variant} = Experiments.variant(conn, key)
    {send_resp(conn, 200, ""), variant}
  end

  defp browser(term) do
    %{conn(:get, "/") | secret_key_base: @secret}
    |> put_resp_cookie("_lg_xp", term, sign: true)
  end

  defp stored(previous) do
    %{recycle_cookies(conn(:get, "/"), previous) | secret_key_base: @secret}
    |> fetch_cookies(signed: ["_lg_xp"])
    |> Map.get(:cookies)
    |> Map.get("_lg_xp")
  end

  @tag scenario: "web-shell/FR-1951/S2"
  test "a forced variant sticks until an empty parameter clears it" do
    declare([Front])

    {first, :b} = read(open("/?ab_front=b"), :front)
    assert Experiments.assignments(first).front == %{variant: :b, forced: true}

    {second, :b} = read(open("/", first), :front)
    assert Experiments.assignments(second).front == %{variant: :b, forced: true}

    {third, _variant} = read(open("/?ab_front=", second), :front)
    {last, variant} = read(open("/", third), :front)

    assert variant == Bucket.variant(:front, 1, stored(last).v, Front.experiment().variants)
    assert Experiments.assignments(last).front == %{variant: variant, forced: false}
  end

  @tag scenario: "web-shell/FR-1951/S3"
  test "an unknown query variant is ignored" do
    declare([Front])

    {conn, variant} = read(open("/?ab_front=zzz"), :front)

    assert conn.status == 200
    assert variant == Bucket.variant(:front, 1, stored(conn).v, Front.experiment().variants)
    assert Experiments.assignments(conn).front.forced == false
  end

  @tag scenario: "web-shell/FR-1951/S4"
  test "a crawler sees the control, forced, and gets no cookie" do
    declare([Front])

    {conn, variant} = read(open("/?ab_front=b", nil, @googlebot), :front)

    assert variant == :a
    assert Experiments.assignments(conn).front.forced
    refute Map.has_key?(conn.resp_cookies, "_lg_xp")
  end

  @tag scenario: "web-shell/FR-1951/S5"
  test "peeking enrols nobody" do
    declare([Front])

    fresh = open("/")
    assert Experiments.peek(fresh, :front) == nil
    refute Map.has_key?(send_resp(fresh, 200, "").resp_cookies, "_lg_xp")

    enrolled = browser(%{v: "visitor-b", a: %{front: {:b, 1, false, []}}})
    assert Experiments.peek(open("/", enrolled), :front) == :b
  end

  @tag scenario: "web-shell/FR-1952/S3"
  test "an enrolled browser keeps its variant through a weight change; a new version reshuffles" do
    enrolled = browser(%{v: "visitor-a", a: %{front: {:a, 1, false, []}}})

    declare([FrontReweighted])
    {kept, :a} = read(open("/", enrolled), :front)

    declare([FrontBumped])
    {bumped, variant} = read(open("/", kept), :front)

    assert variant == Bucket.variant(:front, 2, "visitor-a", FrontBumped.experiment().variants)
    assert stored(bumped).a.front == {variant, 2, false, []}
  end
end
