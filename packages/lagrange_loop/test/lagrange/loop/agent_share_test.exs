defmodule Lagrange.Loop.AgentShareTest do
  # protects: coding-loop/FR-1955 the health pass's agent share check weighs
  # every account's agent session records of the window once per call, groups
  # them by cwd into loop, lane and foreign workloads, names a foreign
  # workload's systemd unit from the running `claude` processes, and alerts a
  # foreign workload at or over its share and loops under their reserved share.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.AgentShare

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    homes = Path.join(dir, "home")
    dev1 = Path.join(homes, "dev1")
    dev2 = Path.join(homes, "dev2")
    proc = Path.join(dir, "proc")

    # A `claude` of the stand's user unit, and a shell of another unit.
    put!(Path.join(proc, "100/comm"), "claude\n")

    put!(
      Path.join(proc, "100/cgroup"),
      "0::/user.slice/user-1001.slice/user@1001.service/app.slice/resher-stand.service\n"
    )

    put!(Path.join(proc, "200/comm"), "bash\n")
    put!(Path.join(proc, "200/cgroup"), "0::/system.slice/other.service\n")

    stand = Path.join(dev1, "stand-screens")

    systemctl = fn
      "resher-stand.service", "1001" -> stand
      _unit, _uid -> nil
    end

    now = DateTime.truncate(DateTime.utc_now(), :second)
    opts = [homes: [dev1, dev2], now: now, proc: proc, systemctl: systemctl]
    {:ok, dev1: dev1, dev2: dev2, now: now, opts: opts}
  end

  defp put!(path, text) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  # One session file of `home`, each call `{message id, cwd, minutes ago, output tokens}`.
  defp session!(home, session, calls, config \\ ".claude") do
    lines =
      for {id, cwd, ago, output} <- calls do
        JSON.encode!(%{
          "type" => "assistant",
          "cwd" => cwd,
          "sessionId" => session,
          "timestamp" => DateTime.to_iso8601(DateTime.add(DateTime.utc_now(), -ago * 60)),
          "message" => %{"id" => id, "usage" => %{"output_tokens" => output}}
        })
      end

    path = Path.join([home, config, "projects", "slug", session <> ".jsonl"])
    put!(path, Enum.join(lines, "\n") <> "\n")
    path
  end

  @tag scenario: "coding-loop/FR-1955/S1"
  test "a foreign workload over its share is alerted with its unit, share, sessions and the loops' share",
       ctx do
    screens = Path.join(ctx.dev1, "stand-screens/screens")
    session!(ctx.dev1, "s1", [{"m1", Path.join(screens, "_tools"), 10, 70}])

    session!(
      ctx.dev1,
      "s2",
      [{"m2", Path.join(screens, "a/b"), 20, 70}],
      ".config/lagrange/claude/acc"
    )

    session!(ctx.dev1, "s3", [{"m3", Path.join(ctx.dev1, "loops/.loop-slots/x"), 5, 20}])
    session!(ctx.dev2, "s4", [{"m4", Path.join(ctx.dev2, "orch"), 5, 40}])

    share = AgentShare.share(ctx.opts)

    assert share.total == 1000
    assert_in_delta share.loops_share, 0.1, 1.0e-9

    assert [foreign | _] = share.workloads

    assert %{
             workload: "dev1/stand-screens/screens",
             kind: :foreign,
             dir: ^screens,
             unit: "resher-stand.service",
             weighted: 700,
             sessions: 2
           } = foreign

    assert [alert] = AgentShare.alerts(share)
    assert alert.key == "agent-share:dev1/stand-screens/screens"

    assert alert.cause =~
             "dev1/stand-screens/screens (foreign, unit resher-stand.service, 2 sessions)"

    assert alert.cause =~ "took 70% of the agent session usage of the last 120 min"
    assert alert.cause =~ "the loops took 10%"
    assert alert.act =~ "report only"
  end

  @tag scenario: "coding-loop/FR-1955/S2"
  test "a foreign workload under its share raises nothing", ctx do
    session!(ctx.dev1, "s1", [{"m1", Path.join(ctx.dev1, "stand-screens/screens"), 10, 20}])
    session!(ctx.dev1, "s2", [{"m2", Path.join(ctx.dev1, "loops/slot"), 10, 60}])
    session!(ctx.dev2, "s3", [{"m3", Path.join(ctx.dev2, "work/lane"), 10, 20}])

    share = AgentShare.share(ctx.opts)

    assert [%{kind: :loop, share: 0.6}, _, _] = share.workloads
    assert AgentShare.alerts(share) == []

    assert AgentShare.alerts(share, foreign_share: 0.2) |> Enum.map(& &1.key) ==
             ["agent-share:dev1/stand-screens/screens"]
  end

  @tag scenario: "coding-loop/FR-1955/S3"
  test "loops under their reserved share raise agent-share:loops naming the largest other workload",
       ctx do
    session!(ctx.dev1, "s1", [{"m1", Path.join(ctx.dev1, "loops/slot"), 10, 5}])
    session!(ctx.dev2, "s2", [{"m2", Path.join(ctx.dev2, "orch"), 10, 95}])

    share = AgentShare.share(ctx.opts)

    assert [alert] = AgentShare.alerts(share)
    assert alert.key == "agent-share:loops"
    assert alert.cause =~ "the loops took 5% of the agent session usage of the last 120 min"
    assert alert.cause =~ "under their reserved 10%"
    assert alert.cause =~ "dev2/orch (lane, no unit, 1 sessions) with 95%"
    assert AgentShare.alerts(share, loops_reserved: 0.05) == []
  end

  @tag scenario: "coding-loop/FR-1955/S4"
  test "records outside the window, files untouched in it, and repeated message ids count nothing",
       ctx do
    lane = Path.join(ctx.dev2, "orch")

    session!(ctx.dev2, "s1", [
      {"m1", lane, 10, 10},
      {"m1", lane, 10, 10},
      {"m2", lane, 130, 1000}
    ])

    old = session!(ctx.dev2, "s2", [{"m3", lane, 10, 1000}])
    File.touch!(old, DateTime.to_unix(ctx.now) - 3 * 3600)

    # The same call copied into a resumed session's file.
    session!(ctx.dev1, "s3", [{"m1", lane, 10, 10}])

    share = AgentShare.share(ctx.opts)

    assert share.total == 50
    assert [%{workload: "dev2/orch", kind: :lane, sessions: 1}] = share.workloads
    assert AgentShare.alerts(share) |> Enum.map(& &1.key) == ["agent-share:loops"]
    assert AgentShare.share(Keyword.put(ctx.opts, :window_s, 60)).total == 0
  end
end
