defmodule Lagrange.Loop.WatchDeliverTest do
  # protects: coding-loop/FR-462 the watch delivers each recorded answer in a
  # transient unit in the run slice within the room the limit of loops
  # leaves, retries a failed delivery and after the third reopens the ask.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the delivery runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Agent.Cli
  alias Lagrange.Loop.{Decide, Limits}
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  @scr "openspec/changes/c/scr/001-why.md"
  @missing "lagrange-loop-no-such-cli"

  # A `systemd-run` that records its arguments and marks its unit live, and
  # a `systemctl` that answers the version probe and reports a unit active
  # while the `live` file lists it.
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
    case "$*" in
      *Version*) echo 255 ;;
      *ActiveState*)
        for u in "$@"; do :; done
        if grep -qx "$u" "$d/live" 2>/dev/null; then echo active; else echo inactive; fi ;;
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

  defp calls(bin) do
    case File.read(Path.join(bin, "systemd-run.calls")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp live(bin) do
    case File.read(Path.join(bin, "live")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  # The unit of `run` ends: the user manager no longer lists it.
  defp unit_ends(bin, run) do
    File.write!(
      Path.join(bin, "live"),
      Enum.map_join(live(bin) -- ["lagrange-answer-" <> short(run)], "", &(&1 <> "\n"))
    )
  end

  defp unit_tick(root, bin, opts \\ []),
    do: tick(root, [start: :unit, path: bin <> ":" <> System.get_env("PATH", "")] ++ opts)

  defp short(run), do: String.slice(run.id, 0, 8)

  defp item(run) do
    [item] =
      Item |> Ash.read!() |> Enum.filter(&(&1.target == "ask:" <> run.id and !&1.closed_at))

    item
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

  # A run of `c` parked on a change request by the scripted coder, whose
  # next turn is `next`.
  defp parked!(dir, next) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "wip", @scr => "evidence"}}, next])

    [run] = runs(loop)
    {root, run, script}
  end

  # The command the unit of `call` runs, as `mix lagrange.loop` arguments.
  defp command(call) do
    [_, command] = String.split(call, " -- ")
    [_mix, "lagrange.loop" | args] = String.split(command, " ")
    args
  end

  defp loop!(root, args, runner) do
    File.cd!(root, fn ->
      capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(args, runner: runner) end)
    end)
  end

  @tag scenario: "coding-loop/FR-462/S1"
  test "deliveries wait for room", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    Limits.set_turns(2)
    runs = for n <- 1..5, do: waiting_run!(root, "c#{n}")
    order = Enum.map([3, 1, 5, 2, 4], &Enum.at(runs, &1 - 1))
    Enum.each(order, &record!(root, &1, "go on"))

    unit_tick(root, bin)

    assert Enum.map(calls(bin), &command/1) ==
             Enum.map(Enum.take(order, 2), &["deliver", short(&1)])

    assert length(live(bin)) == 2

    unit_tick(root, bin)
    assert length(calls(bin)) == 2

    [first | _] = order
    unit_ends(bin, first)
    Ash.update!(item(first), %{}, action: :close)
    unit_tick(root, bin)

    assert Enum.map(calls(bin), &command/1) ==
             Enum.map(Enum.take(order, 3), &["deliver", short(&1)])

    assert length(live(bin)) == 2
  end

  @tag scenario: "coding-loop/FR-462/S2"
  test "the unit is in the slice", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    run = waiting_run!(root, "c1")
    record!(root, run, "go on")

    unit_tick(root, bin)

    assert [call] = calls(bin)
    assert call =~ "--unit lagrange-answer-#{short(run)} "
    assert call =~ "--slice lagrange-runs.slice "
    assert command(call) == ["deliver", short(run)]
    refute_received {:started, _, _, _}
    assert Ash.get!(TaskRun, run.id).state == :waiting
  end

  @tag scenario: "coding-loop/FR-462/S3"
  test "a failed delivery is retried, then asked again", %{dir: dir} do
    {root, run, _script} = parked!(dir, %{write: %{"lib/a.ex" => "a"}})
    bin = fakes(dir)
    record!(root, run, "go on")

    # `coding-loop/FR-10180`: the try after a second failure waits 60 s, and a
    # second failure on one cause holds the run, so each names its own agent.
    for {n, agent} <- [{1, "a"}, {2, "b"}, {3, "c"}] do
      missing = [
        agent: Cli,
        agent_opts: [executable: @missing <> agent],
        check: fn d, _, _, _ -> check(d) end
      ]

      unit_tick(root, bin, now: DateTime.add(DateTime.utc_now(), 61 * n))
      assert length(calls(bin)) == n
      assert %{decision: "go on", decided_by: "ann"} = item(run)
      out = loop!(root, command(List.last(calls(bin))), missing)
      assert out =~ @missing
      unit_ends(bin, run)
      assert Ash.get!(TaskRun, run.id).state == :waiting
    end

    unit_tick(root, bin)

    assert length(calls(bin)) == 3
    reopened = item(run)
    assert reopened.decision == nil
    assert reopened.reason =~ "not delivered after 3 tries"
    assert reopened.reason =~ @missing
  end

  @tag scenario: "coding-loop/FR-462/S4"
  test "a restart loses nothing", %{dir: dir} do
    test = self()

    {root, run, script} =
      parked!(dir, %{
        run: fn req -> send(test, {:turn, req.prompt, req.resume}) end,
        write: %{"lib/a.ex" => "a"}
      })

    bin = fakes(dir)
    record!(root, run, "keep the sku keys")

    unit_tick(root, bin)

    assert [call] = calls(bin)

    runner = [
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ -> check(d) end,
      prepare: false
    ]

    assert loop!(root, command(call), runner) =~ "run #{short(run)}: converged"
    assert_received {:turn, prompt, resume}
    assert prompt =~ "keep the sku keys"
    assert resume == run.session_id
    assert Ash.get!(TaskRun, run.id).state == :converged

    assert [] =
             Item
             |> Ash.read!()
             |> Enum.filter(&(&1.target == "ask:" <> run.id and !&1.closed_at))
  end
end
