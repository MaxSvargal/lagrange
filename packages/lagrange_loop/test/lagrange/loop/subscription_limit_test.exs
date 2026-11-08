defmodule Lagrange.Loop.SubscriptionLimitTest do
  # protects: a coder turn the agent CLI refuses for the plan's usage limit
  # holds the loops of its account until the reset, spends no repair,
  # leaves the loops of another account running and resumes the session.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Inbox, LimitHold}
  alias Lagrange.Loop.Agent.Stream
  alias Lagrange.Loop.Store.Hold

  @account "/home/one/.claude"

  setup do
    LagrangeTestKit.Env.with_env(%{"CLAUDE_CONFIG_DIR" => @account})
  end

  defp rejected(type, resets_at) do
    [
      %{"type" => "system", "subtype" => "init", "session_id" => "s1"},
      %{
        "type" => "rate_limit_event",
        "rate_limit_info" => %{
          "status" => "rejected",
          "resetsAt" => resets_at,
          "rateLimitType" => type,
          "utilization" => 1.0
        },
        "session_id" => "s1"
      },
      %{
        "type" => "result",
        "subtype" => "success",
        "is_error" => true,
        "result" => "You've hit your limit",
        "session_id" => "s1"
      }
    ]
  end

  defp now_s, do: System.system_time(:second)

  defp stamp(request),
    do: send(self(), {:turn_at, System.system_time(:millisecond), request.resume})

  test "a rejected rate_limit_event reads as a refusal of its kind with the reset time" do
    assert {:quota, 1_700_000_000} = Stream.limit(rejected("seven_day", 1_700_000_000))
    assert {:rate_limit, 1_700_000_000} = Stream.limit(rejected("five_hour", 1_700_000_000))
  end

  test "a result with the usage-limit message and no event reads as a refusal with no reset" do
    events = [
      %{
        "type" => "result",
        "is_error" => true,
        "result" => "5-hour limit reached",
        "session_id" => "s"
      }
    ]

    assert {:rate_limit, nil} = Stream.limit(events)
  end

  test "an allowed event, a warning and a plain error are no refusal" do
    allowed = %{
      "type" => "rate_limit_event",
      "rate_limit_info" => %{"status" => "allowed_warning", "rateLimitType" => "five_hour"}
    }

    boom = %{"type" => "result", "is_error" => true, "result" => "API Error: 500"}
    assert Stream.limit([allowed, %{"type" => "result", "result" => "ok"}]) == nil
    assert Stream.limit([allowed, boom]) == nil
  end

  @tag scenario: "coding-loop/FR-013/S1"
  test "a refused repair waits for the reset, keeps its repair count and resumes its session",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[limit_wait: 1]")
    reset = now_s() + 2

    steps = [
      %{write: %{"lib/a.ex" => "RED"}},
      %{replay: rejected("seven_day", reset), run: &stamp/1},
      %{write: %{"lib/a.ex" => "a"}, run: &stamp/1}
    ]

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)

    [first, refused, resumed] = ScriptedAgent.requests(script)
    assert refused.resume == first.session
    assert resumed.resume == first.session
    assert_received {:turn_at, _, _}
    assert_received {:turn_at, at, _}
    assert at >= reset * 1000
    assert [%{data: %{"round" => 1}}] = events(loop, "repair")
    assert [%{data: %{"kind" => "quota"}}] = events(loop, "limit_hold")

    assert [item] = Enum.filter(Inbox.items(root), &(&1.kind == "notice"))
    assert item.addressee == "orchestrator"
    assert item.reason =~ "quota"
    assert item.reason =~ DateTime.to_iso8601(DateTime.from_unix!(reset))
    assert Enum.all?(Inbox.items(root), &(&1.addressee != "person"))
  end

  @tag scenario: "coding-loop/FR-013/S2"
  test "a second loop on the account starts no turn before the reset and its running turn completes",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    reset = now_s() + 2
    LimitHold.place(@account, DateTime.from_unix!(reset), "quota", "loop")

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, run: &stamp/1}])

    assert_received {:turn_at, at, _}
    assert at >= reset * 1000
  end

  @tag scenario: "coding-loop/FR-013/S2"
  test "a hold placed during a turn does not cut it short", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    place = fn _ ->
      LimitHold.place(@account, DateTime.from_unix!(now_s() + 1), "quota", "loop")
    end

    {{:ok, :converged, _loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, run: place}])

    assert length(ScriptedAgent.requests(script)) == 1
  end

  @tag scenario: "coding-loop/FR-013/S3"
  test "a refusal with no reset time waits limit_wait and resumes the session", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[limit_wait: 2]")

    refused = [
      %{
        "type" => "result",
        "is_error" => true,
        "result" => "5-hour limit reached",
        "session_id" => "s"
      }
    ]

    steps = [
      %{replay: refused, run: &stamp/1},
      %{write: %{"lib/a.ex" => "a"}, run: &stamp/1}
    ]

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)
    assert_received {:turn_at, first, _}
    assert_received {:turn_at, second, _}
    assert second - first >= 1_900
    assert length(ScriptedAgent.requests(script)) == 2
    assert [%{data: %{"kind" => "rate_limit"}}] = events(loop, "limit_hold")
  end

  @tag scenario: "coding-loop/FR-013/S4"
  test "a loop on another account keeps running", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    other_reset = now_s() + 60
    LimitHold.place("/home/two/.claude", DateTime.from_unix!(other_reset), "quota", "loop")

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, run: &stamp/1}])

    assert_received {:turn_at, at, _}
    assert at < other_reset * 1000
    assert [%{target: "limit:/home/two/.claude"}] = Ash.read!(Hold)
  end

  @tag scenario: "coding-loop/FR-013/S4"
  test "status lists the hold with its account", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    LimitHold.place(
      "/home/two/.claude",
      DateTime.from_unix!(now_s() + 60),
      "quota refused",
      "loop"
    )

    assert Enum.any?(Lagrange.Loop.PriorityHold.lines(root), &(&1 =~ "limit:/home/two/.claude"))
  end
end
