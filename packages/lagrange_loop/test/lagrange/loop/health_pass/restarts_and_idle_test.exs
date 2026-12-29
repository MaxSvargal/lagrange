defmodule Lagrange.Loop.HealthPass.RestartsAndIdleTest do
  # protects: coding-loop/FR-1962 a loop unit that restarts more than 3 times in
  # 15 min is an alert naming its last error line, a system unit too with its
  # system journal (deployment/FR-2629); coding-loop/FR-1947 a check
  # host idle while work waits is an `idle:HOST` alert naming the top cause.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HealthPass, Repo}
  alias Lagrange.Loop.Store.{Event, Loop, Setting}

  @t0 ~U[2026-11-29 12:00:00Z]

  setup %{dir: dir} do
    units = Path.join(dir, "units")
    File.mkdir_p!(units)
    {:ok, units: units, log: Path.join(dir, "decisions.tsv")}
  end

  defp at(minutes), do: DateTime.add(@t0, minutes * 60)
  defp pass(ctx, now), do: HealthPass.findings(log: ctx.log, units: ctx.units, now: now)
  defp keyed(findings, prefix), do: Enum.filter(findings, &String.starts_with?(&1.key, prefix))

  defp fresh!(units) do
    for f <- Path.wildcard(Path.join(units, "*.txt")), do: File.touch!(f)
  end

  @tag scenario: "coding-loop/FR-1962/S1"
  test "a unit past 3 restarts in 15 min is named with its last error line", ctx do
    File.write!(Path.join(ctx.units, "restarts-dev1.txt"), """
    lagrange-loop-resher.service 4 ** (UndefinedFunctionError) function Resher.X.name/0 is undefined
    lagrange-loop-lagrange.service 3 a passing hiccup
    """)

    assert [finding] = keyed(pass(ctx, DateTime.utc_now()), "restarts:")
    assert finding.key == "restarts:dev1:lagrange-loop-resher.service"
    assert finding.cause =~ "restarted 4 times in 15 min"
    assert finding.cause =~ "Resher.X.name/0 is undefined"

    File.write!(Path.join(ctx.units, "restarts-dev1.txt"), "")
    assert keyed(pass(ctx, DateTime.utc_now()), "restarts:") == []
  end

  @tag scenario: "deployment/FR-2629/S2"
  test "a system unit past 3 restarts is named with its exit status and its system journal",
       ctx do
    File.write!(Path.join(ctx.units, "restarts-system.txt"), """
    lagrange-console-serve.service 4 lagrange-console-serve.service: Main process exited, code=exited, status=203/EXEC
    """)

    assert [finding] = keyed(pass(ctx, DateTime.utc_now()), "restarts:")
    assert finding.key == "restarts:system:lagrange-console-serve.service"
    assert finding.cause =~ "restarted 4 times in 15 min"
    assert finding.cause =~ "status=203/EXEC"
    assert finding.act =~ "`journalctl -u lagrange-console-serve.service`"
    refute finding.act =~ "--user"
  end

  defp idle_files!(units, load, agents) do
    File.write!(Path.join(units, "checkload-gate@ci.txt"), "load #{load} 64\n")
    File.write!(Path.join(units, "agents-host.txt"), "agents #{agents}\n")
  end

  defp ready!(root, n \\ 5) do
    value =
      JSON.encode!(%{
        "at" => DateTime.to_iso8601(DateTime.utc_now()),
        "interval" => 60,
        "ready" => n,
        "cause" => "waiting on the claim held by x"
      })

    Ash.create!(Setting, %{key: "watch_tick:" <> root, value: value}, action: :put)
  end

  @tag scenario: "coding-loop/FR-1947/S1"
  test "a check host idle for 15 min while changes wait is idle:HOST with the top cause", ctx do
    ready!("/r")
    idle_files!(ctx.units, 3.5, 1)

    for m <- [0, 5, 10] do
      fresh!(ctx.units)
      assert keyed(pass(ctx, at(m)), "idle:") == []
    end

    fresh!(ctx.units)
    assert [finding] = keyed(pass(ctx, at(15)), "idle:")
    assert finding.key == "idle:gate@ci"
    assert finding.cause =~ "idle for 15 min"
    assert finding.cause =~ "5 changes the watch of /r may start"
    assert finding.cause =~ "top cause: waiting on the claim held by x"
  end

  @tag scenario: "coding-loop/FR-12303/S3"
  test "a loop that waits for a check seat is work that waits on an idle host", ctx do
    loop = Ash.create!(Loop, %{repo_root: "/r", changes: ["c"], base: "main"}, action: :start)

    wait =
      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          repo_root: "/r",
          kind: "seat_wait",
          data: %{"place" => 3, "reason" => "every seat is busy"}
        },
        action: :record
      )

    Repo.query!("update events set inserted_at = $1 where seq = $2", [at(-30), wait.seq])
    idle_files!(ctx.units, 3.5, 1)

    for m <- [0, 5, 10] do
      fresh!(ctx.units)
      assert keyed(pass(ctx, at(m)), "idle:") == []
    end

    fresh!(ctx.units)
    assert [finding] = keyed(pass(ctx, at(15)), "idle:")
    assert finding.cause =~ "1 live loops wait for a check seat"
    assert finding.cause =~ "for 45 min, queued 3 when it began: every seat is busy"
  end

  @tag scenario: "coding-loop/FR-1947/S2"
  test "a busy check host, many agents or no waiting work raise nothing", ctx do
    ready!("/r")
    idle_files!(ctx.units, 20.0, 1)
    for m <- [0, 5, 10, 15], do: assert(keyed(pass(ctx, at(m)), "idle:") == [])

    idle_files!(ctx.units, 1.0, 3)
    for m <- [20, 25, 30, 35], do: assert(keyed(pass(ctx, at(m)), "idle:") == [])

    ready!("/r", 0)
    idle_files!(ctx.units, 1.0, 0)
    for m <- [40, 45, 50, 55, 60], do: assert(keyed(pass(ctx, at(m)), "idle:") == [])
  end
end
