defmodule Lagrange.Loop.CheckinTest do
  # protects: coding-loop/FR-2037 one read-only command answers an
  # orchestrator check-in: what ended since the last one, who holds slots
  # and seats, green against main, and the runs that went quiet.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Checkin
  alias Lagrange.Loop.Store.{Event, Loop}

  defp loop!(root, outcome) do
    loop =
      Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main", kind: "code"},
        action: :start
      )

    if outcome, do: Ash.update!(loop, %{outcome: outcome}, action: :finish), else: loop
  end

  defp at!(table, id, column, at) do
    Lagrange.Loop.Repo.query!("UPDATE #{table} SET #{column} = $1 WHERE id = $2", [
      at,
      Ecto.UUID.dump!(id)
    ])
  end

  defp dead_pid do
    {out, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(out)
  end

  defp opts(dir, extra) do
    Keyword.merge([state_dir: Path.join(dir, "state"), load: fn -> 8.0 end, cpus: 16], extra)
  end

  @tag scenario: "coding-loop/FR-2037/S1"
  test "only what is new since the last check-in", %{dir: dir} do
    now = DateTime.utc_now()
    old = loop!("/r", :stalled)
    new = loop!("/r", :waiting)
    at!("loops", old.id, "finished_at", DateTime.add(now, -7200))
    at!("loops", new.id, "finished_at", DateTime.add(now, -600))
    state = Path.join([dir, "state", "lagrange"])
    File.mkdir_p!(state)
    File.write!(Path.join(state, "checkin-cursor"), DateTime.to_iso8601(DateTime.add(now, -3600)))

    first = Checkin.run(opts(dir, now: now))
    second = Checkin.run(opts(dir, now: DateTime.add(now, 60)))

    assert [%{"exit" => 10, "loop" => id}] = first["ended"]
    assert id == new.id
    assert second["ended"] == []
    assert first["load"]["per_cpu"] == 0.5
  end

  @tag scenario: "coding-loop/FR-2037/S2"
  test "a dead holder is named and nothing is freed", %{dir: dir} do
    pool = Path.join(dir, "pool")
    File.mkdir_p!(pool)
    dead = dead_pid()
    File.write!(Path.join(pool, "1.owner"), "loop-1")
    File.write!(Path.join(pool, "1.hold"), "#{dead} Mon Jan  1 00:00:00 2024")
    seats = Path.join([dir, "state", "gatehouse"])
    File.mkdir_p!(seats)
    seat = Path.join(seats, "heavy-47001")
    File.write!(seat, JSON.encode!(%{"pid" => System.pid(), "label" => "gate"}))

    report = Checkin.run(opts(dir, pools: [pool], now: DateTime.utc_now()))

    assert %{"pid" => ^dead, "alive" => false} =
             Enum.find(report["holders"], &(&1["kind"] == "slot"))

    assert %{"pid" => pid, "alive" => true} =
             Enum.find(report["holders"], &(&1["kind"] == "seat"))

    assert pid == System.pid()
    assert File.exists?(Path.join(pool, "1.owner"))
    assert File.exists?(seat)
  end

  @tag scenario: "coding-loop/FR-2037/S3"
  test "green behind main and a quiet run", %{dir: dir} do
    src = Path.join(dir, "src")
    File.mkdir_p!(src)
    git!(src, ["init", "-q", "-b", "main"])

    commit = [
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@example.com",
      "commit",
      "-q",
      "--allow-empty",
      "-m"
    ]

    git!(src, commit ++ ["one"])
    git!(src, ["branch", "green"])
    for n <- 1..40, do: git!(src, commit ++ ["c#{n}"])
    mirror = Path.join(dir, "mirror.git")
    git!(dir, ["clone", "-q", "--bare", src, mirror])

    now = DateTime.utc_now()
    quiet = loop!("/r", nil)
    busy = loop!("/r2", nil)
    at!("loops", quiet.id, "inserted_at", DateTime.add(now, -7200))
    at!("loops", busy.id, "inserted_at", DateTime.add(now, -7200))
    last = DateTime.add(now, -2700)

    for {loop, at} <- [{quiet, last}, {busy, DateTime.add(now, -60)}] do
      event =
        Ash.create!(Event, %{loop_id: loop.id, repo_root: "/r", kind: "step", data: %{}},
          action: :record
        )

      Lagrange.Loop.Repo.query!("UPDATE events SET inserted_at = $1 WHERE seq = $2", [
        at,
        event.seq
      ])
    end

    report = Checkin.run(opts(dir, mirrors: [mirror], now: now))

    assert [%{"behind" => 40, "age_hours" => age}] = report["green"]
    assert is_float(age)
    assert [%{"loop" => id, "last_event" => stamp}] = report["stalled"]
    assert id == quiet.id
    assert stamp == DateTime.to_iso8601(last)
  end
end
