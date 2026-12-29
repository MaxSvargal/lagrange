defmodule Lagrange.Loop.GateWaitTest do
  # protects: coding-loop/FR-12302 a gate that waits for a check seat writes one event when the
  # wait begins and one when it ends, with the place, the refusal, the seconds and the seat.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Gate, GateWait}
  alias Lagrange.Loop.Store.{Event, Loop}

  @refusal """
  lagrange-lane-gate: lagrange-runs.slice has 9 MB of its 20 MB, under the 6 MB of lagrange mix:YzouAGg6==; the host is busy
  lagrange-lane-gate: run mix-7-1 of lagrange queued 3
  """
  @waits "lagrange-mix: every seat of lagrange on ci is busy and no room; this run waits for the first free seat\n"
  @seat "lane-gate: seat 4 of lagrange runs tree abc in lagrange-runs.slice as u, attached\n"

  # A gate whose command prints `lines`, a pause between them.
  defp gate(dir, lines) do
    script = Path.join(dir, "gate-#{System.unique_integer([:positive])}.sh")
    body = Enum.map_join(lines, "sleep 0.1\n", &"cat <<'OUT' >&2\n#{&1}OUT\n")
    File.write!(script, "#!/bin/sh\n" <> body)
    File.chmod!(script, 0o755)

    fn d, gate, base, opts ->
      Gate.check(d, gate, base, [command: [script], ready: false] ++ opts)
      check(d)
    end
  end

  defp waits(dir, name, lines) do
    root = repo!(Path.join(dir, name), %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], check: gate(dir, lines))

    for e <- events(loop), e.kind in ["seat_wait", "seat_taken"], do: {e.kind, e.data}
  end

  @tag scenario: "coding-loop/FR-12302/S1"
  test "a gate that waits for a seat records its wait and the seat that took it", %{dir: dir} do
    lines = [@refusal, @waits, @refusal, @seat <> "lagrange-lane-gate: a later line\n"]

    assert [{"seat_wait", wait}, {"seat_taken", taken} | _] = waits(dir, "a", lines)
    assert wait["place"] == 3
    assert wait["task"] == "1.1"
    assert wait["reason"] =~ "has 9 MB of its 20 MB, under the 6 MB of lagrange mix; the host"
    assert taken["seat"] == "4"
    assert taken["reason"] == wait["reason"]
    assert is_integer(taken["seconds"])
  end

  @tag scenario: "coding-loop/FR-12302/S2"
  test "a wait that ends with no seat is closed, and a gate that did not wait writes nothing",
       %{dir: dir} do
    assert [{"seat_wait", %{"place" => nil}}, {"seat_taken", %{"seat" => nil}} | _] =
             waits(dir, "none", [@waits, "lagrange-mix: waited 7200 s for a seat; stopped\n"])

    here = "lagrange-mix: x; the light run goes to the warm checkout /w here (host=local)\n"

    assert [{"seat_wait", _}, {"seat_taken", %{"seat" => "local"}} | _] =
             waits(dir, "here", [@waits, here])

    assert waits(dir, "free", [@seat]) == []
  end

  defp event!(loop, kind, minutes_ago) do
    e =
      Ash.create!(Event, %{loop_id: loop.id, repo_root: loop.repo_root, kind: kind, data: %{}},
        action: :record
      )

    at = DateTime.add(DateTime.utc_now(), -minutes_ago * 60)

    Lagrange.Loop.Repo.query!("update events set inserted_at = $1 where seq = $2", [at, e.seq])
  end

  @tag scenario: "coding-loop/FR-12304/S1"
  test "the seconds of a wait are those between its two events, an open one's up to now", %{
    dir: dir
  } do
    loop = Ash.create!(Loop, %{repo_root: dir, changes: ["c"], base: "main"}, action: :start)
    now = DateTime.utc_now()
    ago = &DateTime.add(now, -&1 * 60)
    minutes = &round(GateWait.seconds(loop.id, ago.(&1), now) / 60)

    event!(loop, "seat_wait", 400)
    event!(loop, "seat_wait", 100)
    event!(loop, "seat_taken", 70)
    event!(loop, "gate_run", 60)
    assert minutes.(200) == 30
    assert minutes.(80) == 10
    assert minutes.(500) == 150
    assert GateWait.open(now) == %{}

    event!(loop, "seat_wait", 20)
    assert minutes.(200) == 50
    assert %{kind: "seat_wait"} = GateWait.open(now)[loop.id]
    assert GateWait.open(DateTime.add(now, 7200)) == %{}
  end
end
