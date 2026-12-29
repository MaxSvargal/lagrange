defmodule Lagrange.Loop.WatchDeliveryBoundTest do
  # protects: coding-loop/FR-1976 a delivery that has not begun its command
  # within the begin bound, or runs past the wall bound, ends: its unit is
  # stopped, its answer is due again, its slot is free and the orchestrator
  # is alerted.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the delivery runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Decide, Delivery, Limits}
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  @scr "openspec/changes/c/scr/001-why.md"

  # A `systemd-run` that records its arguments and marks its unit live, and
  # a `systemctl` that reports a unit active while the `live` file lists it
  # and records each `stop`, which ends the unit.
  defp fakes(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    script!(bin, "systemd-run", """
    d=$(dirname "$0")
    printf '%s\\n' "$*" >> "$d/systemd-run.calls"
    while [ $# -gt 0 ]; do
      if [ "$1" = "--unit" ]; then echo "$2" >> "$d/live"; fi
      shift
    done
    """)

    script!(bin, "systemctl", """
    d=$(dirname "$0")
    for u in "$@"; do :; done
    case "$*" in
      *Version*) echo 255 ;;
      *ActiveState*)
        if grep -qx "$u" "$d/live" 2>/dev/null; then echo active; else echo inactive; fi ;;
      *list-units*)
        [ -f "$d/live" ] && sed 's/$/.service loaded active running delivery/' "$d/live" ;;
      *" stop "*)
        echo "$u" >> "$d/stopped"
        grep -vx "$u" "$d/live" > "$d/live.new" 2>/dev/null; mv "$d/live.new" "$d/live" ;;
      *) : ;;
    esac
    """)

    bin
  end

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp lines(bin, file) do
    case File.read(Path.join(bin, file)) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp unit_tick(root, bin, minutes) do
    now = DateTime.add(DateTime.utc_now(), minutes * 60)
    tick(root, start: :unit, now: now, path: bin <> ":" <> System.get_env("PATH", ""))
  end

  defp short(run), do: String.slice(run.id, 0, 8)
  defp unit(run), do: "lagrange-answer-" <> short(run)

  defp rec(root, run), do: Enum.find(Delivery.recorded(root), fn {r, _} -> r.id == run.id end)

  defp failures(run) do
    for e <- Ash.read!(Event), e.task_run_id == run.id, e.kind == "delivery_failed", do: e
  end

  defp alerts do
    for i <- Ash.read!(Item), i.kind == "delivery_bound", is_nil(i.closed_at), do: i
  end

  # A run of change `name` waiting on its ask, its loop ended `waiting`.
  defp waiting_run!(root, name) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: [name], base: "main"}, action: :start)
    Ash.update!(loop, %{outcome: :waiting}, action: :finish)

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: name, task: "1.1", branch: "loop/#{name}"},
      action: :start
    )
    |> Ash.update!(%{ask: "which table holds the rows of #{name}?"}, action: :park)
  end

  defp record!(root, run, text) do
    assert {:ok, :decided, _} =
             Decide.decide(root, {:run, run.id}, text, person: "ann", surface: "cli")
  end

  @tag scenario: "coding-loop/FR-1976/S1"
  test "a delivery that never begins is ended", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    Limits.set_turns(2)
    hung = waiting_run!(root, "c1")
    began = waiting_run!(root, "c2")
    record!(root, hung, "go on")
    record!(root, began, "go on")

    unit_tick(root, bin, 0)
    assert length(lines(bin, "systemd-run.calls")) == 2
    Delivery.began(root, rec(root, began))

    unit_tick(root, bin, 14)
    assert lines(bin, "stopped") == []
    assert failures(hung) == []

    unit_tick(root, bin, 16)
    assert lines(bin, "stopped") == [unit(hung)]
    assert [failed] = failures(hung)
    assert failed.data["reason"] =~ "did not begin its turn within 15 minutes"
    assert failures(began) == []

    # The answer is due again and its slot is free: the same tick starts it anew.
    assert [_, _, again] = lines(bin, "systemd-run.calls")
    assert again =~ "--unit #{unit(hung)} "
    assert {_, %{decision: "go on"}} = rec(root, hung)

    assert [alert] = alerts()
    assert alert.addressee == "orchestrator"
    assert alert.reason =~ "run #{short(hung)}"
    assert alert.reason =~ "15 minutes"
    assert alert.evidence =~ unit(hung)
  end

  # guards: an answer decided while the unit of the run's last delivery still ends
  # is delivered once that unit is gone, with no failed try.
  test "an answer waits for the unit of the run's last delivery to end", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    Limits.set_turns(2)
    run = waiting_run!(root, "c1")
    File.write!(Path.join(bin, "live"), unit(run) <> "\n")
    record!(root, run, "go on")

    unit_tick(root, bin, 0)
    assert lines(bin, "systemd-run.calls") == []
    assert failures(run) == []

    File.write!(Path.join(bin, "live"), "")
    unit_tick(root, bin, 1)
    assert [call] = lines(bin, "systemd-run.calls")
    assert call =~ "--unit #{unit(run)} "
  end

  @tag scenario: "coding-loop/FR-1976/S2"
  test "a delivery past the wall bound is ended", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    live = waiting_run!(root, "c1")
    gone = waiting_run!(root, "c2")
    record!(root, live, "go on")
    record!(root, gone, "go on")
    Limits.set_turns(2)

    unit_tick(root, bin, 0)
    calls = lines(bin, "systemd-run.calls")
    assert length(calls) == 2
    assert Enum.all?(calls, &(&1 =~ "-p RuntimeMaxSec=21600 "))
    Delivery.began(root, rec(root, live))
    Delivery.began(root, rec(root, gone))

    unit_tick(root, bin, 179)
    assert lines(bin, "stopped") == []

    # systemd ended one unit at its `RuntimeMaxSec`; the other still runs.
    File.write!(Path.join(bin, "live"), unit(live) <> "\n")
    unit_tick(root, bin, 181)

    assert lines(bin, "stopped") == [unit(live)]

    for run <- [live, gone] do
      assert [failed] = failures(run)
      assert failed.data["reason"] =~ "ran past the wall bound of 180 minutes"
    end

    assert length(lines(bin, "systemd-run.calls")) == 4

    assert alerts() |> Enum.map(& &1.evidence) |> Enum.sort() ==
             Enum.sort([
               "journalctl --user -u #{unit(live)}",
               "journalctl --user -u #{unit(gone)}"
             ])
  end

  @tag scenario: "coding-loop/FR-12304/S3"
  test "a delivery's waits for a check seat are not counted to its wall bound", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    waited = waiting_run!(root, "c1")
    worked = waiting_run!(root, "c2")
    for run <- [waited, worked], do: record!(root, run, "go on")
    Limits.set_turns(2)

    unit_tick(root, bin, 0)
    for run <- [waited, worked], do: Delivery.began(root, rec(root, run))
    now = DateTime.utc_now()

    for {kind, minutes} <- [{"seat_wait", 10}, {"seat_taken", 100}] do
      Ash.Seed.seed!(Event, %{
        loop_id: waited.loop_id,
        repo_root: root,
        kind: kind,
        data: %{},
        inserted_at: DateTime.add(now, minutes * 60)
      })
    end

    unit_tick(root, bin, 181)
    assert lines(bin, "stopped") == [unit(worked)]

    unit_tick(root, bin, 271)
    assert unit(waited) in lines(bin, "stopped")
    assert [failed] = failures(waited)
    assert failed.data["reason"] =~ "ran past the wall bound of 180 minutes"
  end

  @tag scenario: "coding-loop/FR-1976/S3"
  test "the delivery's command marks its beginning before the turn", %{dir: dir} do
    test = self()
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", @scr => "evidence"}},
        %{
          run: fn _req ->
            [run] = runs(Ash.get!(Loop, loop_id(root)))
            send(test, {:began, Delivery.began?(root, rec(root, run))})
          end,
          write: %{"lib/a.ex" => "a"}
        }
      ])

    [run] = runs(loop)
    bin = fakes(dir)
    record!(root, run, "go on")
    unit_tick(root, bin, 0)
    [call] = lines(bin, "systemd-run.calls")
    [_, command] = String.split(call, " -- ")
    [_mix, "lagrange.loop" | args] = String.split(command, " ")

    runner = [
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ -> check(d) end,
      prepare: false
    ]

    File.cd!(root, fn ->
      capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(args, runner: runner) end)
    end)

    assert_received {:began, true}
  end

  defp loop_id(root) do
    [loop] = Loop |> Ash.read!() |> Enum.filter(&(&1.repo_root == root))
    loop.id
  end
end
