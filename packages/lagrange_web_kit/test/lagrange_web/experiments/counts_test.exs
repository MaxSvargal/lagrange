defmodule LagrangeWeb.Experiments.CountsTest do
  @moduledoc "A browser's enrolment and each declared goal are emitted once, and forced, crawler and undeclared goals emit nothing (`observability/FR-047`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Plug.Conn
  import Plug.Test

  alias LagrangeWeb.Experiments

  defmodule Counted do
    use LagrangeWeb.Experiments.Declaration,
      key: :counted,
      variants: [a: 5000, b: 5000],
      control: :a,
      goals: [:brief]
  end

  @secret String.duplicate("k", 64)

  setup do
    with_config(:lagrange_web_kit, [{LagrangeWeb.Experiments, [declarations: [Counted]]}])
    test = self()
    id = "experiment-counts-#{inspect(test)}"

    :telemetry.attach_many(
      id,
      [[:lagrange, :experiment, :enrolled], [:lagrange, :experiment, :goal]],
      fn event, _measurements, metadata, _config ->
        if metadata.experiment == :counted and self() == test,
          do: send(test, {:counted, List.last(event), metadata})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
  end

  defp open(path, previous, user_agent) do
    conn = conn(:get, path)
    conn = if previous, do: recycle_cookies(conn, previous), else: conn

    %{put_req_header(conn, "user-agent", user_agent) | secret_key_base: @secret}
    |> Experiments.Plug.call([])
  end

  defp visit(path, previous, goal \\ nil, user_agent \\ "Mozilla/5.0") do
    {conn, _variant} = path |> open(previous, user_agent) |> Experiments.variant(:counted)
    conn = if goal, do: Experiments.goal(conn, :counted, goal), else: conn
    send_resp(conn, 200, "")
  end

  defp events do
    receive do
      {:counted, event, metadata} -> [{event, metadata} | events()]
    after
      0 -> []
    end
  end

  @tag scenario: "observability/FR-047/S1"
  test "a browser counts once however often it returns" do
    first = visit("/", nil)
    reloaded = Enum.reduce(1..5, first, fn _reload, previous -> visit("/", previous) end)
    Enum.reduce(1..3, reloaded, fn _report, previous -> visit("/", previous, :brief) end)

    assert [{:enrolled, enrolled}, {:goal, goal}] = events()
    assert Map.keys(enrolled) |> Enum.sort() == [:experiment, :variant]
    assert goal == Map.put(enrolled, :goal, :brief)
  end

  @tag scenario: "observability/FR-047/S1"
  test "a goal reported on a request that reads no variant counts once" do
    enrolled = visit("/", nil)

    Enum.reduce(1..3, enrolled, fn _report, previous ->
      conn(:post, "/brief")
      |> recycle_cookies(previous)
      |> Map.put(:secret_key_base, @secret)
      |> Experiments.Plug.call([])
      |> Experiments.goal(:counted, :brief)
      |> send_resp(200, "")
    end)

    assert [{:enrolled, _enrolled}, {:goal, %{goal: :brief}}] = events()
  end

  @tag scenario: "observability/FR-047/S2"
  test "forced, crawler and undeclared goals count nothing" do
    visit("/?ab_counted=b", nil, :brief)
    visit("/", nil, :brief, "Mozilla/5.0 (compatible; bingbot/2.0)")

    enrolled =
      %{conn(:get, "/") | secret_key_base: @secret}
      |> put_resp_cookie("_lg_xp", %{v: "visitor", a: %{counted: {:b, 1, false, []}}}, sign: true)

    visit("/", enrolled, :signed_up)

    assert events() == []
  end
end
