defmodule Lagrange.Loop.LaunchWindowTest do
  # protects: coding-loop/FR-1876 a launch the account's 5-hour window cannot hold
  # is deferred to the reset (or refused on request), an unreadable window never
  # defers; coding-loop/FR-1877 a short window moves a mechanical task to sonnet
  # and defers a coding task; coding-loop/FR-1878 three deferrals in a window are
  # one alert that resolves at the reset.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HealthPass, Inbox, LaunchWindow, LimitHold}
  alias Lagrange.Loop.Store.{Event, Setting}
  alias Lagrange.Loop.Stand.ScriptedAgent

  @now ~U[2026-11-28 18:00:00Z]
  @reset ~U[2026-11-28 20:30:00Z]
  @size 1_000_000

  defp uses(fraction),
    do: %{
      "acc" => %{
        "used" => fraction,
        "window" => "five_hour",
        "resets_at" => DateTime.to_unix(@reset)
      }
    }

  defp ask(brief, now, opts),
    do:
      LaunchWindow.decide(
        "acc",
        brief,
        now,
        Keyword.merge(
          [uses: %{}, turns: [], window_size: @size, sonnet_ratio: 0.2, history: []],
          opts
        )
      )

  describe "coding-loop/FR-1876 the window gate" do
    @tag scenario: "coding-loop/FR-1876/S1"
    test "a launch past the window waits for the reset", _ctx do
      brief = %{tokens: 400_000, model: "opus", kind: :code}

      assert {:defer, @reset, reason} = ask(brief, @now, uses: uses(0.9))
      assert reason =~ "acc"
      assert reason =~ "2026-11-28T20:30:00Z"

      assert {:refuse, refusal} = ask(brief, @now, uses: uses(0.9), on_short: :refuse)
      assert refusal =~ "2026-11-28T20:30:00Z"

      assert {:launch, "opus", %{model: "opus"}} = ask(brief, @now, uses: uses(0.5))

      # The pass after the reset: the use row is older than the window.
      after_reset = DateTime.add(@reset, 60)
      assert {:launch, "opus", _} = ask(brief, after_reset, uses: uses(0.9))
    end

    test "turns of the window are a lower bound when no use row is fresh" do
      brief = %{tokens: 400_000, model: "opus", kind: :code}
      turns = [%{at: DateTime.add(@now, -3600), tokens: 700_000}]

      assert {:defer, until, _} = ask(brief, @now, turns: turns)
      assert until == DateTime.add(DateTime.add(@now, -3600), 5 * 3600)

      old = [%{at: DateTime.add(@now, -6 * 3600), tokens: 900_000}]
      assert {:launch, "opus", _} = ask(brief, @now, turns: old)
    end

    test "a brief with no budget costs the median of the last 10 launches of its kind" do
      assert LaunchWindow.cost(%{kind: :code}, history: [10, 30, 20]) == 20
      assert LaunchWindow.cost(%{kind: :code, tokens: 5}, history: [10, 30, 20]) == 5
      assert LaunchWindow.cost(%{kind: :code}, history: []) == nil
    end

    @tag scenario: "coding-loop/FR-1876/S2"
    test "an unreadable window launches as before" do
      brief = %{tokens: 5_000_000, model: "opus", kind: :code}

      assert LaunchWindow.remaining("acc", @now, window_size: @size) == :unknown

      # The default reader sees the use row `LimitHold.observe/2` keeps.
      LimitHold.observe("acc", [
        %{
          "type" => "rate_limit_event",
          "rate_limit_info" => %{
            "utilization" => 0.9,
            "rateLimitType" => "five_hour",
            "resetsAt" => DateTime.to_unix(@reset)
          }
        }
      ])

      assert {:ok, %{used: 900_000, resets_at: @reset}} =
               LaunchWindow.remaining("acc", @now, window_size: @size)

      Lagrange.Loop.Store.Setting
      |> Ash.read!()
      |> Enum.each(&Ash.destroy!/1)

      assert {:launch, "opus", %{model: "opus"}} = ask(brief, @now, [])

      # A weekly row alone says nothing about the 5-hour window.
      weekly = %{"acc" => %{"used" => 0.99, "window" => "weekly"}}
      assert {:launch, "opus", _} = ask(brief, @now, uses: weekly)
    end
  end

  describe "coding-loop/FR-1877 the model pick" do
    @tag scenario: "coding-loop/FR-1877/S1"
    test "a short window moves a mechanical task to sonnet" do
      mechanical = %{tokens: 400_000, model: "opus", kind: :mechanical}
      coding = %{tokens: 400_000, model: "opus", kind: :code}

      assert {:launch, "sonnet", record} = ask(mechanical, @now, uses: uses(0.7))
      assert record.model == "sonnet"
      assert record.briefed == "opus"

      assert {:defer, @reset, _} = ask(coding, @now, uses: uses(0.7))

      # Too short even for sonnet: the mechanical task waits as well.
      assert {:defer, @reset, _} = ask(mechanical, @now, uses: uses(0.98))

      # A task briefed on haiku never moves to the dearer sonnet.
      assert {:defer, @reset, _} = ask(%{mechanical | model: "haiku"}, @now, uses: uses(0.7))
    end
  end

  describe "coding-loop/FR-1878 one alert per window" do
    setup %{dir: dir} do
      root = repo!(dir, %{})
      {:ok, root: root, log: Path.join(dir, "decisions.tsv")}
    end

    defp launch_keys(findings),
      do: for(f <- findings, String.starts_with?(f.key, "launch:deferred:"), do: f)

    @tag scenario: "coding-loop/FR-1878/S1"
    test "three deferrals in a window are one alert", ctx do
      for id <- ~w(a b c), do: LaunchWindow.defer("acc", id, @reset, "window short", @now)

      for _ <- 1..2 do
        assert [f] = launch_keys(HealthPass.findings(now: @now, log: ctx.log, units: nil))
        assert f.key == "launch:deferred:acc:2026-11-28T20:30:00Z"
        assert f.cause =~ "3 launches"
        assert f.cause =~ "acc"
        assert f.cause =~ "2026-11-28T20:30:00Z"
      end

      HealthPass.run(ctx.root, now: @now, log: ctx.log, units: nil, config: [])
      LaunchWindow.defer("acc", "d", @reset, "window short", @now)
      HealthPass.run(ctx.root, now: @now, log: ctx.log, units: nil, config: [])

      alerts = for i <- Inbox.rows(HealthPass.repository(ctx.root)), i.kind == "alert", do: i
      assert [item] = Enum.filter(alerts, &String.starts_with?(&1.key, "alert:launch:deferred:"))
      assert item.reason =~ "4 launches"

      after_reset = DateTime.add(@reset, 60)
      assert launch_keys(HealthPass.findings(now: after_reset, log: ctx.log, units: nil)) == []
    end
  end

  describe "the production readers" do
    defp set!(key, value), do: Ash.create!(Setting, %{key: key, value: value}, action: :put)

    defp turn!(data),
      do: Ash.create!(Event, %{repo_root: "/r", kind: "turn", data: data}, action: :record)

    test "the window size and the sonnet ratio are per-account settings; unset, nothing defers" do
      brief = %{tokens: 400_000, model: "opus", kind: :mechanical}
      assert {:launch, "opus", _} = LaunchWindow.decide("acc", brief, @now, uses: uses(0.7))

      set!("launch.window_size:acc", "1000000")
      assert {:defer, @reset, _} = LaunchWindow.decide("acc", brief, @now, uses: uses(0.7))

      set!("launch.sonnet_ratio", "0.2")
      assert {:launch, "sonnet", _} = LaunchWindow.decide("acc", brief, @now, uses: uses(0.7))
    end

    test "the turn records of the account are the usage of its window and its launch history" do
      now = DateTime.utc_now()
      turn!(%{"account" => "acc", "weighted" => 300_000, "task_kind" => "code"})
      turn!(%{"account" => "other", "weighted" => 900_000, "task_kind" => "code"})
      turn!(%{"account" => "acc", "weighted" => 100_000, "task_kind" => "gate"})

      assert [%{tokens: 300_000}, %{tokens: 100_000}] = LaunchWindow.turns("acc", now)
      assert LaunchWindow.turns("acc", DateTime.add(now, 6 * 3600)) == []
      assert LaunchWindow.history(:code) == [300_000, 900_000]

      set!("launch.window_size:acc", "900000")
      brief = %{model: "opus", kind: :code}
      # 400000 used by the records of acc, the median of the kind (600000) as cost
      assert {:defer, _, _} = LaunchWindow.decide("acc", brief, now, [])
      assert {:launch, "opus", _} = LaunchWindow.decide("acc", %{brief | kind: :gate}, now, [])
    end
  end

  describe "the runner starts a launch past the window after the reset" do
    @account "/home/one/.claude"
    @config "[limit_wait: 1, session_tokens: 400000, config_dir: #{inspect(@account)}]"

    setup do
      LagrangeTestKit.Env.with_env(%{"CLAUDE_CONFIG_DIR" => @account})
    end

    defp window!(fraction, seconds) do
      reset = System.os_time(:second) + seconds

      LimitHold.observe(@account, [
        %{
          "type" => "rate_limit_event",
          "rate_limit_info" => %{
            "utilization" => fraction,
            "rateLimitType" => "five_hour",
            "resetsAt" => reset
          }
        }
      ])

      set!("launch.window_size:" <> @account, "1000000")
      set!("launch.sonnet_ratio", "0.2")
      reset
    end

    defp stamp(request),
      do: send(self(), {:turn_at, System.os_time(:millisecond), request.model})

    @tag scenario: "coding-loop/FR-1876/S1"
    test "a coding task waits for the reset, is recorded deferred and starts after it", %{
      dir: dir
    } do
      root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: @config)
      reset = window!(0.9, div(LagrangeTestKit.Load.scale(4_000), 1_000))

      {{:ok, :converged, loop}, script} =
        run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, run: &stamp/1}])

      assert_received {:turn_at, at, _model}
      assert at >= reset * 1000
      assert length(ScriptedAgent.requests(script)) == 1

      assert [%{data: %{"account" => @account, "launch" => "c/1.1"}}] =
               events(loop, "launch_deferred")

      assert LaunchWindow.deferred(~U[2000-01-01 00:00:00Z]) == []
    end

    @tag scenario: "coding-loop/FR-1877/S1"
    test "a mechanical task starts at once on sonnet and the record names the model",
         %{dir: dir} do
      root =
        repo!(dir, %{"c" => %{tasks: tasks(["1.1 One {tier: mechanical}"])}},
          config: String.replace_prefix(@config, "[", ~s([tiers: [mechanical: "opus"], ))
        )

      reset = window!(0.7, 600)

      {{:ok, :converged, loop}, script} =
        run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, run: &stamp/1}])

      assert_received {:turn_at, at, model}
      assert at < reset * 1000
      assert model[:model] == "sonnet"
      assert [%{model: sent}] = ScriptedAgent.requests(script)
      assert sent[:model] == "sonnet"

      assert [%{data: %{"model" => "sonnet", "briefed_model" => briefed}}] =
               events(loop, "turn")

      refute briefed =~ "sonnet"
      assert events(loop, "launch_deferred") == []
    end
  end
end
