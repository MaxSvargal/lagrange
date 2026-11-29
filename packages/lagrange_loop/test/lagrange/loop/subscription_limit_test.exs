defmodule Lagrange.Loop.SubscriptionLimitTest do
  # guards: resets lie minutes ahead, so a turn that waited in place for the
  # hold would outlive the test instead of passing it.
  # protects: a coder or reviewer turn the agent CLI refuses for the plan's
  # usage limit holds its account until the reset, ends the turn at once with
  # its run parked and its slot free, spends no repair and leaves the loops of
  # another account running.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, LimitHold, Settle}
  alias Lagrange.Loop.Agent.Stream
  alias Lagrange.Loop.Store.Hold

  @account "/home/one/.claude"
  # The loop's default account is `config_dir:` (`coding-loop/FR-471`).
  @config "[config_dir: #{inspect(@account)}]"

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

  # The module under test reads the OS wall clock (`DateTime.utc_now/0`), so the
  # test reads the same clock. `System.system_time/1` is the Erlang clock, which
  # drifts from the OS clock by milliseconds under load.
  defp now_s, do: System.os_time(:second)

  # A refusal whose reset lies `seconds` after the turn that reads it, told to the test as
  # `{:reset, at}`: a reset taken when the test starts may be past by the time a slow turn
  # reaches it.
  defp refused_in(type, seconds) do
    fn _request ->
      reset = now_s() + seconds
      send(self(), {:reset, reset})
      rejected(type, reset)
    end
  end

  defp stamp(request),
    do: send(self(), {:turn_at, System.os_time(:millisecond), request.resume})

  test "a rejected rate_limit_event reads as a refusal of its kind with the reset time" do
    assert %{kind: :quota, resets_at: 1_700_000_000} =
             Stream.limit(rejected("seven_day", 1_700_000_000))

    assert %{kind: :rate_limit, resets_at: 1_700_000_000, source: :event} =
             Stream.limit(rejected("five_hour", 1_700_000_000))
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

    assert %{kind: :rate_limit, resets_at: nil, source: :text, text: "5-hour limit reached"} =
             Stream.limit(events)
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
  test "a refused repair ends the turn at once, keeps its repair count and parks on the hold",
       %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: "[limit_wait: 1, config_dir: #{inspect(@account)}]"
      )

    steps = [
      %{write: %{"lib/a.ex" => "RED"}},
      %{replay: refused_in("seven_day", 600), run: &stamp/1}
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    assert_received {:reset, reset}
    until = DateTime.from_unix!(reset)

    assert [_first, _refused] = ScriptedAgent.requests(script)
    assert [run] = runs(loop)
    assert run.state == :waiting
    assert Settle.limited?(run.ask)
    assert run.ask =~ DateTime.to_iso8601(until)
    assert DateTime.compare(LimitHold.until(@account), until) == :eq
    assert [%{data: %{"round" => 1}}] = events(loop, "repair")
    assert [%{data: %{"kind" => "quota"}}] = events(loop, "limit_hold")
    assert [_] = events(loop, "limit_refused")

    assert [item] = Enum.filter(Inbox.items(root), &(&1.kind == "notice"))
    assert item.addressee == "orchestrator"
    assert item.reason =~ "quota"
    assert item.reason =~ DateTime.to_iso8601(until)
    assert Enum.all?(Inbox.items(root), &(&1.addressee != "person"))
  end

  @tag scenario: "coding-loop/FR-013/S2"
  test "a second loop on the account starts no session before the reset and parks at once",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: @config)
    reset = now_s() + 600
    LimitHold.place(@account, DateTime.from_unix!(reset), "quota", "loop")

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, run: &stamp/1}])

    refute_received {:turn_at, _, _}
    assert ScriptedAgent.requests(script) == []
    assert [run] = runs(loop)
    assert Settle.limited?(run.ask)
  end

  @tag scenario: "coding-loop/FR-013/S2"
  test "a hold placed during a turn does not cut it short", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: @config)

    place = fn _ ->
      LimitHold.place(@account, DateTime.from_unix!(now_s() + 1), "quota", "loop")
    end

    {{:ok, :converged, _loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, run: place}])

    assert length(ScriptedAgent.requests(script)) == 1
  end

  @tag scenario: "coding-loop/FR-013/S3"
  test "a refusal with no reset time holds the account limit_wait and parks the run",
       %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: "[limit_wait: 600, config_dir: #{inspect(@account)}]"
      )

    refused = [
      %{
        "type" => "result",
        "is_error" => true,
        "result" => "5-hour limit reached",
        "session_id" => "s"
      }
    ]

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{replay: refused, run: &stamp/1}])

    assert_received {:turn_at, _, _}
    assert length(ScriptedAgent.requests(script)) == 1
    assert [%{data: %{"kind" => "rate_limit"}}] = events(loop, "limit_hold")
    assert DateTime.diff(LimitHold.until(@account), DateTime.utc_now()) > 500
    assert [run] = runs(loop)
    assert Settle.limited?(run.ask)
  end

  @tag scenario: "coding-loop/FR-013/S4"
  test "a loop on another account keeps running", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: @config)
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
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: @config)

    LimitHold.place(
      "/home/two/.claude",
      DateTime.from_unix!(now_s() + 60),
      "quota refused",
      "loop"
    )

    assert Enum.any?(Lagrange.Loop.PriorityHold.lines(root), &(&1 =~ "limit:/home/two/.claude"))
  end

  # A refusal read from the result text alone, its reset already past.
  defp text_refusal,
    do: [
      %{
        "type" => "result",
        "is_error" => true,
        "result" => "5-hour limit reached|#{now_s() - 100}",
        "session_id" => "s"
      }
    ]

  test "a reset already past retries at once without limit_wait", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: "[limit_wait: 60, config_dir: #{inspect(@account)}]"
      )

    steps = [
      %{replay: rejected("five_hour", now_s() - 100), run: &stamp/1},
      %{write: %{"lib/a.ex" => "a"}, run: &stamp/1}
    ]

    {{:ok, :converged, _loop}, script} = run_loop(root, ["c"], steps)
    assert_received {:turn_at, first, _}
    assert_received {:turn_at, second, _}
    assert second - first < 5_000
    assert length(ScriptedAgent.requests(script)) == 2
  end

  @tag scenario: "coding-loop/FR-013/S5"
  test "a refusal that repeats past its reset ends as a fault naming the text", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: "[limit_wait: 1, config_dir: #{inspect(@account)}]"
      )

    steps = List.duplicate(%{replay: text_refusal()}, 3)

    {{:ok, :failed, loop}, script} = run_loop(root, ["c"], steps)
    assert length(ScriptedAgent.requests(script)) == 3
    assert [%{data: %{"reason" => reason}}] = events(loop, "harness_fault")
    assert reason =~ "5-hour limit reached"

    assert Enum.any?(
             Inbox.items(root),
             &(&1.kind == "notice" and &1.reason =~ "5-hour limit reached")
           )
  end

  @tag scenario: "coding-loop/FR-013/S5"
  test "a past reset repeated three times is a fault too", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: @config)
    steps = List.duplicate(%{replay: rejected("five_hour", now_s() - 100)}, 3)

    {{:ok, :failed, loop}, _} = run_loop(root, ["c"], steps)
    assert [_] = events(loop, "harness_fault")
  end

  @tag scenario: "coding-loop/FR-013/S5"
  test "a rejected event with a future reset parks the run and is never a fault", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: @config)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{replay: refused_in("five_hour", 600)}])

    assert length(ScriptedAgent.requests(script)) == 1
    assert events(loop, "harness_fault") == []
    assert [run] = runs(loop)
    assert Settle.limited?(run.ask)
  end

  @tag scenario: "coding-loop/FR-013/S7"
  test "a refused review holds the account and ends at once, not graded", %{dir: dir} do
    config = Lagrange.Loop.Config.validate(limit_wait: 1)

    script =
      ScriptedAgent.start([
        %{replay: refused_in("five_hour", 600), run: &stamp/1},
        %{note: %{"verdict" => "pass", "findings" => []}, run: &stamp/1}
      ])

    ctx = %{
      config: config,
      radius: :contained,
      agent: ScriptedAgent,
      agent_opts: [script: script]
    }

    review = Lagrange.Loop.Reviewer.review(dir, "review", ctx)
    assert review.verdict == :unknown
    assert Settle.limited?(review.error)
    assert_received {:reset, reset}
    assert_received {:turn_at, _, _}

    assert DateTime.compare(
             LimitHold.until(LimitHold.account(config)),
             DateTime.from_unix!(reset)
           ) == :eq

    assert length(ScriptedAgent.requests(script)) == 1
  end

  @tag scenario: "coding-loop/FR-013/S7"
  test "a review on a held account starts no session and ends at once", %{dir: dir} do
    LimitHold.place(@account, DateTime.from_unix!(now_s() + 600), "quota", "loop")

    script =
      ScriptedAgent.start([%{note: %{"verdict" => "pass", "findings" => []}, run: &stamp/1}])

    ctx = %{
      config: Lagrange.Loop.Config.validate(config_dir: @account),
      radius: :contained,
      agent: ScriptedAgent,
      agent_opts: [script: script]
    }

    review = Lagrange.Loop.Reviewer.review(dir, "review", ctx)
    assert review.verdict == :unknown
    assert Settle.limited?(review.error)
    refute_received {:turn_at, _, _}
    assert ScriptedAgent.requests(script) == []
  end
end
