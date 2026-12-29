defmodule Lagrange.Loop.HealthPassTest do
  # protects: coding-loop/FR-1616 the health pass finds a failing steward, failed
  # system and user units, a stale watch tick, a long ask and a missed timer, each
  # with a key, a cause, its evidence and an act; coding-loop/FR-1617 each finding
  # is one `alert` item for the orchestrator, kept once, resolved with an event,
  # first in `status`, and `Inbox.wait/3` returns when one opens. coding-loop/FR-1920
  # a beam that compiles or tests on the loop host while a seat of the check host
  # is free is `build:130`, a fallback run then `build:fallback:130` (a routing
  # fault); a fallback while every seat is busy raises nothing (coding-loop/FR-1919).
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  alias Lagrange.Loop.{HealthPass, Inbox}
  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  @t0 ~U[2026-11-28 09:00:00Z]

  setup %{dir: dir} do
    root = repo!(dir, %{})
    {:ok, root: root, log: Path.join(dir, "decisions.tsv"), units: Path.join(dir, "units")}
  end

  defp at(minutes), do: DateTime.add(@t0, minutes * 60)

  defp steward_log!(path, rows) do
    lines =
      for {minutes, result} <- rows do
        Enum.join(
          [
            DateTime.to_iso8601(at(minutes)),
            "steward",
            "lagrange",
            "result answer: #{result}",
            "trigger ask:1; policy entry answer-overflow",
            "trigger row ask:1; Acted-By: steward",
            "answer the run again"
          ],
          "\t"
        )
      end

    File.write!(
      path,
      Enum.join(["date\tsession\trepo\twhat\twhy\tevidence\tundo" | lines], "\n") <> "\n"
    )
  end

  defp keys(findings), do: findings |> Enum.map(& &1.key) |> Enum.sort()

  defp only(ctx, opts), do: HealthPass.findings([log: ctx.log, units: nil] ++ opts)

  describe "coding-loop/FR-1616 the checks" do
    @tag scenario: "coding-loop/FR-1616/S1"
    test "a steward whose last results all failed is a streak and a drought", ctx do
      steward_log!(
        ctx.log,
        [{-1600, "ok: answered"}] ++
          for(m <- 1..6, do: {m, "failed: no model runner for the steward on this host"})
      )

      findings = only(ctx, now: at(10))
      assert keys(findings) == ["steward:failing", "steward:no_success"]

      failing = Enum.find(findings, &(&1.key == "steward:failing"))
      assert failing.cause =~ "the steward's last 6 results failed"
      assert failing.cause =~ "no model runner for the steward on this host"
      assert failing.evidence == ctx.log
      assert failing.act != ""

      steward_log!(
        ctx.log,
        for(m <- 1..6, do: {m, "failed: no model runner"}) ++ [{7, "ok: answered"}]
      )

      assert only(ctx, now: at(10)) == []

      steward_log!(ctx.log, [{1, "ok: answered"}] ++ for(m <- 2..5, do: {m, "failed: x"}))
      assert only(ctx, now: at(10)) == [], "4 failures stay under the streak of 5"
    end

    @tag scenario: "coding-loop/FR-1616/S2"
    test "failed units are one finding per scope and unit family", ctx do
      File.mkdir_p!(ctx.units)

      File.write!(Path.join(ctx.units, "failed-system.txt"), """
      lagrange-scratch@dev1.service loaded failed failed Sweep the scratch space of the loop account dev1
      """)

      File.write!(Path.join(ctx.units, "failed-dev1.txt"), """
      lagrange-answer-41b6b63d.service loaded failed failed lagrange-answer-41b6b63d.service
      lagrange-answer-e1f51f47.service loaded failed failed lagrange-answer-e1f51f47.service
      lagrange-decide-0a1b2c3d.service loaded failed failed lagrange-decide-0a1b2c3d.service
      """)

      File.write!(Path.join(ctx.units, "failed-dev2.txt"), """
      run-r0f2899ee7e0145b5b40979c5ac0da7c6.scope loaded failed failed nice -n 19 mix test
      run-r31d73ad261734c0d8fd084285038668e.scope loaded failed failed nice -n 19 mix test
      """)

      findings = HealthPass.findings(log: ctx.log, units: ctx.units, now: DateTime.utc_now())

      assert keys(findings) == [
               "unit:dev1:lagrange-answer",
               "unit:dev1:lagrange-decide",
               "unit:dev2:run",
               "unit:system:lagrange-scratch@dev1.service"
             ]

      answers = Enum.find(findings, &(&1.key == "unit:dev1:lagrange-answer"))
      assert answers.cause =~ "2 failed units"
      assert answers.cause =~ "lagrange-answer-41b6b63d.service"
      assert answers.evidence == Path.join(ctx.units, "failed-dev1.txt")
      assert answers.act =~ "reset-failed"
    end

    @tag scenario: "coding-loop/FR-1965/S2"
    test "a failed unit's finding carries the last line of its log", ctx do
      File.mkdir_p!(ctx.units)

      File.write!(Path.join(ctx.units, "failed-system.txt"), """
      lagrange-waste.service loaded failed failed The nightly waste pass
      lagrange-other.service loaded failed failed Another
      """)

      File.write!(
        Path.join(ctx.units, "lasterr-system.txt"),
        "lagrange-waste.service\t** (File.Error) could not read file: permission denied\n"
      )

      findings = HealthPass.findings(log: ctx.log, units: ctx.units, now: DateTime.utc_now())
      waste = Enum.find(findings, &(&1.key == "unit:system:lagrange-waste.service"))
      other = Enum.find(findings, &(&1.key == "unit:system:lagrange-other.service"))

      assert waste.cause =~
               "; last line of lagrange-waste.service: ** (File.Error) could not read file: permission denied"

      refute other.cause =~ "last line"
    end

    @tag scenario: "coding-loop/FR-1616/S2"
    test "a units directory the collector stopped writing is a finding", ctx do
      File.mkdir_p!(ctx.units)
      file = Path.join(ctx.units, "failed-system.txt")
      File.write!(file, "")
      File.touch!(file, DateTime.to_unix(at(0)))

      assert keys(HealthPass.findings(log: ctx.log, units: ctx.units, now: at(11))) == [
               "health:units"
             ]

      assert HealthPass.findings(log: ctx.log, units: ctx.units, now: at(9)) == []
    end

    @tag scenario: "coding-loop/FR-1616/S3"
    test "a watch tick older than three periods is a finding", ctx do
      :ok = HealthPass.ticked(ctx.root, 60, at(0))

      assert only(ctx, now: at(2)) == []
      assert [stale] = only(ctx, now: at(4))
      assert stale.key == "watch:" <> ctx.root
      assert stale.cause =~ "over 3 periods of 60 s"
    end

    @tag scenario: "coding-loop/FR-1616/S4"
    test "runs waiting on an ask over 30 minutes are one finding per repository", ctx do
      loop =
        Ash.create!(
          Loop,
          %{repo_root: ctx.root, changes: ["c"], base: "main", kind: "code", owner: System.pid()},
          action: :start
        )

      for task <- ["1.1", "1.2"] do
        TaskRun
        |> Ash.create!(
          %{loop_id: loop.id, repo_root: ctx.root, change: "c", task: task, branch: "loop/c/x"},
          action: :start
        )
        |> Ash.update!(%{ask: "which way?"}, action: :park)
      end

      assert only(ctx, now: DateTime.add(DateTime.utc_now(), 29 * 60)) == []
      assert [asks] = only(ctx, now: DateTime.add(DateTime.utc_now(), 31 * 60))
      assert asks.key == "asks:" <> ctx.root
      assert asks.cause =~ "2 runs wait on an ask"
    end

    @tag scenario: "coding-loop/FR-1616/S5"
    test "a timer that missed two periods is a finding, by its interval or its calendar", ctx do
      File.mkdir_p!(ctx.units)

      File.write!(Path.join(ctx.units, "timers-system.txt"), """
      TimersMonotonic={ OnUnitActiveUSec=5min ; next_elapse=1month 16h }
      TimersMonotonic={ OnBootUSec=5min ; next_elapse=5min }
      NextElapseUSecRealtime=
      LastTriggerUSec=Sat 2026-11-28 09:00:00 UTC
      Id=lagrange-steward.timer
      ActiveState=active

      TimersCalendar={ OnCalendar=*-*-* 05:00:00 ; next_elapse=@1795917600 }
      NextElapseUSecRealtime=Sun 2026-11-29 05:00:00 UTC
      LastTriggerUSec=Sat 2026-11-28 05:00:00 UTC
      Id=lagrange-scratch@dev1.timer
      ActiveState=active
      """)

      File.touch!(Path.join(ctx.units, "timers-system.txt"), DateTime.to_unix(at(11)))
      opts = [log: ctx.log, units: ctx.units]

      assert HealthPass.findings(opts ++ [now: at(9)]) == []
      assert [late] = HealthPass.findings(opts ++ [now: at(11)])
      assert late.key == "timer:system:lagrange-steward.timer"
      assert late.cause =~ "last ran at" and late.cause =~ "2 periods of 300 s"
      assert late.act =~ "restart lagrange-steward.timer"
    end

    @tag scenario: "coding-loop/FR-1616/S6"
    test "a timer whose pass still runs past two periods says so and asks for no restart", ctx do
      File.mkdir_p!(ctx.units)

      File.write!(Path.join(ctx.units, "timers-system.txt"), """
      TimersMonotonic={ OnUnitActiveUSec=5min ; next_elapse=infinity }
      NextElapseUSecRealtime=
      LastTriggerUSec=Sat 2026-11-28 09:00:00 UTC
      Id=lagrange-steward.timer
      ActiveState=active
      SubState=running
      """)

      File.touch!(Path.join(ctx.units, "timers-system.txt"), DateTime.to_unix(at(11)))

      assert [late] = HealthPass.findings(log: ctx.log, units: ctx.units, now: at(11))
      assert late.key == "timer:system:lagrange-steward.timer"
      assert late.cause =~ "started at 2026-11-28T09:00:00Z" and late.cause =~ "still runs"
      assert late.act =~ "journal" and late.act =~ "no restart"
    end
  end

  describe "coding-loop/FR-1617 alert items" do
    @tag scenario: "coding-loop/FR-1617/S1"
    test "each finding is one alert for the orchestrator, sent once, seen from every checkout",
         ctx do
      steward_log!(ctx.log, for(m <- 1..5, do: {m, "failed: no model runner"}))
      sent = Path.join(ctx.root, "sent.jsonl")

      opts = [
        log: ctx.log,
        units: nil,
        now: at(10),
        config: [on_wait: "cat >> #{sent}; echo >> #{sent}"]
      ]

      first = HealthPass.run(ctx.root, opts)
      assert first.opened == ["alert:steward:failing"]
      second = HealthPass.run(ctx.root, opts)
      assert second.opened == []

      assert [line] = sent |> File.read!() |> String.split("\n", trim: true)
      assert JSON.decode!(line)["kind"] == "alert"

      assert [item] = for(i <- Inbox.items(ctx.root), i.kind == "alert", do: i)
      assert item.addressee == "orchestrator"
      assert item.key == "alert:steward:failing"
      assert item.evidence == ctx.log
      assert item.reason =~ "act:"
    end

    @tag scenario: "coding-loop/FR-1617/S2"
    test "a finding gone at the next pass closes its item with a resolved event", ctx do
      steward_log!(ctx.log, for(m <- 1..5, do: {m, "failed: no model runner"}))
      opts = [log: ctx.log, units: nil, now: at(10), config: []]
      HealthPass.run(ctx.root, opts)

      steward_log!(
        ctx.log,
        for(m <- 1..5, do: {m, "failed: no model runner"}) ++ [{6, "ok: answered"}]
      )

      assert HealthPass.run(ctx.root, opts).resolved == ["alert:steward:failing"]
      assert for(i <- Inbox.items(ctx.root), i.kind == "alert", do: i) == []

      repo = HealthPass.repository(ctx.root)

      assert [resolved] =
               Event
               |> Ash.Query.for_read(:in_repo, %{repo_root: repo})
               |> Ash.read!()
               |> Enum.filter(&(&1.kind == "resolved"))

      assert resolved.data["key"] == "alert:steward:failing"
    end

    @tag scenario: "coding-loop/FR-1617/S3"
    test "status prints the open alerts first", ctx do
      steward_log!(ctx.log, for(m <- 1..5, do: {m, "failed: no model runner"}))
      HealthPass.run(ctx.root, log: ctx.log, units: nil, now: at(10), config: [])

      assert "Alerts (1 open):\n" <> rest = HealthPass.alerts(ctx.root)
      assert rest =~ "steward:failing"

      LagrangeTestKit.Shell.capture()
      File.cd!(ctx.root, fn -> Mix.Tasks.Lagrange.Loop.run(["status"]) end)
      assert_received {:mix_shell, :info, [text]}
      assert String.starts_with?(text, "Alerts (1 open):\n- steward:failing: ")
    end

    @tag scenario: "coding-loop/FR-1617/S4"
    test "Inbox.wait returns the item that opens while it waits, and nothing at its end", ctx do
      assert Inbox.wait(ctx.root, 1, poll_ms: 50) == []

      steward_log!(ctx.log, for(m <- 1..5, do: {m, "failed: no model runner"}))
      snapshot = length(LagrangeTestKit.Queries.capture_queries(fn -> Inbox.items(ctx.root) end))
      handler = "inbox-wait-#{inspect(self())}"
      :telemetry.attach(handler, [:lagrange, :loop, :repo, :query], &__MODULE__.queried/4, self())
      on_exit(fn -> :telemetry.detach(handler) end)

      waiter = Task.async(fn -> Inbox.wait(ctx.root, 60, poll_ms: 50) end)
      pid = waiter.pid

      for _ <- 1..snapshot,
          do: assert_receive({:queried, ^pid}, LagrangeTestKit.Load.scale(10_000))

      HealthPass.run(ctx.root, log: ctx.log, units: nil, now: at(10), config: [])

      assert [item] = Task.await(waiter, :infinity)
      assert item.key == "alert:steward:failing"
    end
  end

  def queried(_event, _measurements, _meta, test) do
    if test in Process.get(:"$callers", []), do: send(test, {:queried, self()})
  end

  describe "coding-loop/FR-1920 builds on the loop host" do
    @tag scenario: "coding-loop/FR-1920/S2"
    test "a beam that compiles or tests here is build:130 naming its dir, a fallback build:fallback:130",
         ctx do
      File.mkdir_p!(ctx.units)

      File.write!(Path.join(ctx.units, "builds-host.txt"), """
      build 101 300 dev1 /home/dev1/loops/_loop/slots/lagrange-1/3
      fallback 103 200 dev2 /home/dev2/orch/train-1
      """)

      File.write!(Path.join(ctx.units, "fallback-host.txt"), "")

      File.write!(
        Path.join(ctx.units, "seats-host.txt"),
        "free lagrange 3 16\nbusy resher 0 16\n"
      )

      findings = HealthPass.findings(log: ctx.log, units: ctx.units, now: DateTime.utc_now())

      assert keys(findings) == ["build:130", "build:fallback:130"]
      build = Enum.find(findings, &(&1.key == "build:130"))
      assert build.cause =~ "/home/dev1/loops/_loop/slots/lagrange-1/3 (dev1, pid 101, 300 s)"
      assert build.cause =~ "free seats (3 of lagrange)"
      assert build.evidence == Path.join(ctx.units, "builds-host.txt")
      fell = Enum.find(findings, &(&1.key == "build:fallback:130"))
      assert fell.cause =~ "while the check host has free seats (3 of lagrange)"

      File.write!(Path.join(ctx.units, "builds-host.txt"), "")
      assert HealthPass.findings(log: ctx.log, units: ctx.units, now: DateTime.utc_now()) == []
    end

    @tag scenario: "coding-loop/FR-1920/S3"
    test "no build:130 and no build:fallback:130 while every seat of the check host is busy or unreachable",
         ctx do
      File.mkdir_p!(ctx.units)

      File.write!(Path.join(ctx.units, "builds-host.txt"), """
      fallback 103 200 dev2 /home/dev2/orch/train-1
      build 104 300 dev1 /home/dev1/loops/_loop/slots/lagrange-1/3
      """)

      File.write!(
        Path.join(ctx.units, "seats-host.txt"),
        "busy lagrange 0 16\nunreachable resher\n"
      )

      File.write!(
        Path.join(ctx.units, "fallback-host.txt"),
        "dev2 2026-12-05T10:00:00Z /home/dev2/orch/train-1 every seat of lagrange on gate@ci is busy on 130\n"
      )

      findings = HealthPass.findings(log: ctx.log, units: ctx.units, now: DateTime.utc_now())
      assert keys(findings) == []
    end
  end

  describe "deployment/FR-1692 a burst of SIGKILL on the check host" do
    @tag scenario: "deployment/FR-1692/S1"
    test "over 10 units ended by SIGKILL in one second is killall:178, 10 or fewer is none",
         ctx do
      File.mkdir_p!(ctx.units)
      file = Path.join(ctx.units, "killed-host.txt")

      File.write!(file, "killed 1795995600 3\nkilled 1795995702 40\nkilled 1795995800 12\n")

      findings = HealthPass.findings(log: ctx.log, units: ctx.units, now: DateTime.utc_now())
      assert keys(findings) == ["killall:178"]
      [killall] = findings
      assert killall.cause =~ "40 units of the check host's account ended by SIGKILL"
      assert killall.cause =~ "2026-11-29T23:41:42Z"
      assert killall.cause =~ "2 such seconds in the last hour"
      assert killall.evidence == file

      File.write!(file, "killed 1795995702 10\nkilled 1795995703 1\n")
      assert HealthPass.findings(log: ctx.log, units: ctx.units, now: DateTime.utc_now()) == []
    end
  end

  @host "gate@130.0.0.1"
  @first "2026-11-28T08:57:00Z"

  defp probe!(units, count, class \\ "publickey") do
    File.mkdir_p!(units)
    File.write!(Path.join(units, "heartbeat.txt"), "#{DateTime.to_unix(@t0)}\n")
    ok? = class == "ok"

    File.write!(
      Path.join(units, "checkhost-#{@host}.txt"),
      "2026-11-28T09:00:00Z #{if ok?, do: 0, else: 255} #{class} #{if ok?, do: "-", else: @first} #{count} 3\n"
    )
  end

  defp pass(ctx) do
    me = self()

    HealthPass.run(ctx.root,
      log: ctx.log,
      units: ctx.units,
      now: at(1),
      config: [],
      channel: &send(me, {:person, &1})
    )
  end

  @tag scenario: "coding-loop/FR-2169/S1"
  test "the alert waits for the third refusal, then names the class and the key fix", ctx do
    for count <- [1, 2] do
      probe!(ctx.units, count)
      assert pass(ctx).opened == []
      refute_received {:person, _}
    end

    probe!(ctx.units, 3)
    assert %{opened: ["alert:checkhost:refused:" <> @host]} = pass(ctx)

    assert_received {:person, message}
    assert message =~ "checkhost:refused:#{@host}"
    assert message =~ "publickey"
    assert message =~ @first
    assert message =~ "authorize the loop's fleet key on #{@host}"

    assert [item] = for(i <- Inbox.items(ctx.root), i.kind == "alert", do: i)
    assert item.addressee == "orchestrator"
  end

  @tag scenario: "coding-loop/FR-2169/S2"
  test "a successful probe resolves the item", ctx do
    probe!(ctx.units, 3)
    assert %{opened: [key]} = pass(ctx)

    probe!(ctx.units, 0, "ok")
    assert pass(ctx).resolved == [key]
    assert for(i <- Inbox.items(ctx.root), i.kind == "alert", do: i) == []
  end

  @tag scenario: "coding-loop/FR-2169/S3"
  test "a refusing check host is not reported as an unread units scope", ctx do
    probe!(ctx.units, 3)
    File.write!(Path.join(ctx.units, "unread-#{@host}.txt"), "checkload #{@host}: denied\n")

    findings = HealthPass.findings(log: ctx.log, units: ctx.units, now: at(1))
    assert keys(findings) == ["checkhost:refused:#{@host}"]

    File.write!(Path.join(ctx.units, "unread-dev2.txt"), "restarts dev2: no bus\n")

    assert "health:unread:dev2" in keys(
             HealthPass.findings(log: ctx.log, units: ctx.units, now: at(1))
           )
  end

  @tag scenario: "deployment/FR-2637/S5"
  test "each line of the slow file is its own health:slow alert", ctx do
    File.mkdir_p!(ctx.units)

    File.write!(
      Path.join(ctx.units, "slow-host.txt"),
      "disk last finished 11000 s ago, over its bound of 10800 s\npass ended timeout\n"
    )

    findings = HealthPass.findings(log: ctx.log, units: ctx.units, now: at(1))

    slow =
      for f <- findings, String.starts_with?(f.key, "health:slow:"), into: %{}, do: {f.key, f}

    assert Map.keys(slow) |> Enum.sort() == ["health:slow:disk", "health:slow:pass"]
    assert slow["health:slow:disk"].cause =~ "11000 s ago, over its bound of 10800 s"
    assert slow["health:slow:disk"].act =~ "lagrange-health-disk.service"
    assert slow["health:slow:pass"].act =~ "lagrange-health.service"
  end

  @tag scenario: "coding-loop/FR-2253/S4"
  test "the first refusal row raises the alert", ctx do
    File.mkdir_p!(ctx.units)
    File.write!(Path.join(ctx.units, "heartbeat.txt"), "#{DateTime.to_unix(@t0)}\n")

    File.write!(
      Path.join(ctx.units, "fallback-host.txt"),
      "dev1 2026-11-28T08:59:00Z /home/dev1/loops/demo build:refused:#{@host} publickey\n"
    )

    assert %{opened: ["alert:checkhost:refused:" <> @host]} = pass(ctx)
    assert_received {:person, message}
    assert message =~ "checkhost:refused:#{@host}"
    assert message =~ "publickey"
    assert message =~ "authorize the loop's fleet key on #{@host}"

    # a row older than the collector's hour raises nothing
    File.write!(
      Path.join(ctx.units, "fallback-host.txt"),
      "dev1 2026-11-28T06:00:00Z /home/dev1/loops/demo build:refused:#{@host} publickey\n"
    )

    assert pass(ctx).resolved == ["alert:checkhost:refused:" <> @host]
  end
end
