defmodule Lagrange.Loop.HandRunSlotTest do
  # protects: coding-loop/FR-553 a run started outside the watch takes a slot of the
  # limit or waits for one, and runs in a unit of the run slice the watch counts.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the commands run mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Delivery, Limits, Slot}
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  @slice "lagrange-runs.slice"
  @run "ExecStart={ path=mix ; argv[]=mix lagrange.loop run ; }"

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  # A user manager that lists each file of `units/` as an active unit with the
  # `Slice` and `ExecStart` the file holds, and a `systemd-run` that records its
  # arguments and adds the unit it names, a scope with `--scope`, without running it.
  defp manager!(dir, units) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(Path.join(bin, "units"))
    for u <- units, do: File.write!(Path.join([bin, "units", u]), "Slice=#{@slice}\n#{@run}\n")

    script!(bin, "systemd-run", """
    printf '%s\\n' "$*" >> #{bin}/systemd-run.calls
    ext=service
    while [ $# -gt 0 ] && [ "$1" != "--" ]; do
    #{Lagrange.Loop.UnitManager.setenv_sh(Path.join(bin, "systemd-run.env"))}
      case "$1" in --unit) unit=$2; shift ;; --slice) slice=$2; shift ;; --scope) ext=scope ;; esac
      shift
    done
    printf 'Slice=%s\\n#{@run}\\n' "$slice" > #{bin}/units/$unit.$ext
    """)

    script!(bin, "systemctl", """
    case "$*" in
      *Version*) echo 255 ;;
      *MemoryMax*) echo infinity ;;
      *list-units*)
        for f in #{bin}/units/*; do
          [ -f "$f" ] || continue
          echo "$(basename "$f") loaded active running unit"
        done ;;
      *ExecStart*)
        for u; do
          f="#{bin}/units/$u"
          case "$u" in *.service|*.scope) [ -f "$f" ] && { echo "Id=$u"; cat "$f"; echo; } ;; esac
        done ;;
      *ActiveState*)
        for u; do :; done
        if [ -f "#{bin}/units/$u.service" ] || [ -f "#{bin}/units/$u.scope" ]; then
          echo active
        else
          echo inactive
        fi ;;
    esac
    """)

    bin
  end

  defp loops(n), do: for(i <- 1..n, do: "lagrange-loop-0000000#{i}.service")

  defp host_path(bin), do: bin <> ":" <> System.get_env("PATH", "")

  defp calls(bin) do
    case File.read(Path.join(bin, "systemd-run.calls")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp deliveries(bin), do: Enum.filter(calls(bin), &(&1 =~ " deliver "))

  defp unit_tick(root, bin, opts \\ []),
    do: tick(root, [start: :unit, path: host_path(bin)] ++ opts)

  defp short(run), do: String.slice(run.id, 0, 8)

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

  defp loop!(root, args, bin) do
    File.cd!(root, fn ->
      capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(args, path: host_path(bin)) end)
    end)
  end

  defp decided(run) do
    Item |> Ash.read!() |> Enum.filter(&(&1.target == "ask:" <> run.id and &1.decision))
  end

  @tag scenario: "coding-loop/FR-553/S1"
  test "an answer waits for a slot", %{dir: dir} do
    root = repo!(dir, %{})
    bin = manager!(dir, loops(2))
    Limits.set_turns(2)
    run = waiting_run!(root, "c")

    out = loop!(root, ["answer", short(run), "use the sku"], bin)

    assert out =~ "run #{short(run)}: answer recorded"
    assert out =~ "queued: the machine's limit of 2 loops at once: 2 of 2 in flight: 2 loop"

    unit_tick(root, bin)
    assert deliveries(bin) == []
    assert Ash.get!(TaskRun, run.id).state == :waiting

    File.rm!(Path.join([bin, "units", hd(loops(1))]))
    unit_tick(root, bin)

    assert [call] = deliveries(bin)
    assert call =~ "--unit lagrange-answer-#{short(run)} "
    assert call =~ "--slice #{@slice} "
    assert call =~ "lagrange.loop deliver #{short(run)}"
  end

  @tag scenario: "coding-loop/FR-12294/S3"
  test "a queued answer names why the last delivery of its run failed", %{dir: dir} do
    root = repo!(dir, %{})
    bin = manager!(dir, loops(2))
    Limits.set_turns(2)
    run = waiting_run!(root, "c")

    Ash.create!(
      Event,
      %{
        loop_id: run.loop_id,
        repo_root: root,
        task_run_id: run.id,
        kind: "delivery_failed",
        data: %{"reason" => "** (Mix) no lagrange_loop"}
      },
      action: :record
    )

    out = loop!(root, ["answer", short(run), "use the sku"], bin)

    assert out =~
             "queued: its last delivery failed: ** (Mix) no lagrange_loop; the machine's limit of 2"
  end

  @tag scenario: "coding-loop/FR-553/S2"
  test "no wait", %{dir: dir} do
    root = repo!(dir, %{})
    bin = manager!(dir, loops(2))
    Limits.set_turns(2)
    run = waiting_run!(root, "c")

    out =
      File.cd!(root, fn ->
        capture_io(fn ->
          assert catch_exit(
                   Mix.Tasks.Lagrange.Loop.command(
                     ["answer", short(run), "use the sku", "--no-wait"],
                     path: host_path(bin)
                   )
                 ) == {:shutdown, 75}
        end)
      end)

    assert out =~ "queued: the machine's limit of 2 loops at once: 2 of 2 in flight"
    refute out =~ "answer recorded"
    assert decided(run) == []
    assert Ash.get!(TaskRun, run.id).state == :waiting
    assert calls(bin) == []
  end

  @tag scenario: "coding-loop/FR-553/S3"
  @tag env: %{"LAGRANGE_LOOP_SCOPED" => nil}
  test "a hand-started run is counted while it runs", %{dir: dir} do
    root = repo!(dir, Map.new(~w(a b c d), &{&1, planned()}))
    bin = manager!(dir, [])
    Limits.set_turns(2)

    loop!(root, ["run", "a"], bin)

    assert [scope] = calls(bin)
    assert scope =~ "--scope"
    assert scope =~ "--slice #{@slice} "
    assert scope =~ ~r/ lagrange\.loop run a$/

    assert [unit] = File.ls!(Path.join(bin, "units"))
    assert unit =~ ~r/^lagrange-loop-run-[0-9a-f]{8}\.scope$/
    assert File.read!(Path.join([bin, "units", unit])) =~ "Slice=#{@slice}\n"

    decision =
      Lagrange.Loop.Watch.tick(root,
        base: "main",
        worktrees: Path.join(Path.dirname(root), "worktrees"),
        path: host_path(bin)
      )

    assert [_one] = decision.start
  end

  @tag scenario: "coding-loop/FR-553/S4"
  test "the answer of a decided run is queued", %{dir: dir} do
    root = repo!(dir, %{})
    bin = manager!(dir, loops(1))
    Limits.set_turns(1)
    run = waiting_run!(root, "c")
    assert Limits.in_flight(host_path(bin)) == %{"lagrange-loop-00000001" => "loop"}

    assert {:ok, :decided, :recorded} =
             Lagrange.Loop.Decide.decide(root, {:run, run.id}, "use the sku",
               person: "ann",
               surface: "chat"
             )

    assert [%{decision: "use the sku", closed_at: nil} = item] = decided(run)
    assert item.data["delivery"] == "queued"

    unit_tick(root, bin)
    assert deliveries(bin) == []
    assert hd(decided(run)).data["delivery"] == "queued"
    assert Ash.get!(TaskRun, run.id).state == :waiting

    File.rm!(Path.join([bin, "units", hd(loops(1))]))
    unit_tick(root, bin)

    assert [call] = deliveries(bin)
    assert call =~ "--unit lagrange-answer-#{short(run)} "
    assert call =~ "--slice #{@slice} "
    assert hd(decided(run)).data["delivery"] == "started"
  end

  test "a delivery unit runs the runtime the watch runs", %{dir: dir} do
    root = repo!(dir, %{})
    bin = manager!(dir, [])
    run = waiting_run!(root, "c")
    runtime = Path.join(dir, "resher-5bf38a5499")

    LagrangeTestKit.Env.with_env(%{
      "LAGRANGE_PATH" => runtime,
      "MIX_BUILD_ROOT" => runtime <> ".build"
    })

    loop!(root, ["answer", short(run), "use the sku"], bin)
    unit_tick(root, bin)

    assert [call] = deliveries(bin)
    assert call =~ "--setenv LAGRANGE_PATH --setenv MIX_BUILD_ROOT "
    env = File.read!(Path.join(bin, "systemd-run.env"))
    assert env =~ "LAGRANGE_PATH=#{runtime}\nMIX_BUILD_ROOT=#{runtime}.build\n"
  end

  for value <- [nil, ""] do
    @tag scenario: "coding-loop/FR-12292/S1"
    test "a unit gets no variable the watch holds as #{inspect(value)}", %{dir: dir} do
      root = repo!(dir, %{})
      bin = manager!(dir, [])
      run = waiting_run!(root, "c")

      LagrangeTestKit.Env.with_env(%{
        "LAGRANGE_PATH" => unquote(value),
        "MIX_BUILD_ROOT" => unquote(value)
      })

      loop!(root, ["answer", short(run), "use the sku"], bin)
      unit_tick(root, bin)

      assert [_] = deliveries(bin)
      env = bin |> Path.join("systemd-run.env") |> File.read!() |> String.split("\n", trim: true)
      assert Enum.any?(env, &String.starts_with?(&1, "PATH=/"))
      refute Enum.any?(env, &String.starts_with?(&1, ["LAGRANGE_PATH", "MIX_BUILD_ROOT"]))
      assert Enum.filter(env, &String.ends_with?(&1, "=")) == []
    end
  end

  # Three live loops in the three slots of a pool, the first in its gate, and
  # the answered run of an ended loop, with a startable change `c`.
  defp full_pool!(dir) do
    root =
      repo!(dir, %{
        "c" =>
          planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c.ex` {tokens: 1000}"])})
      })

    bin = manager!(dir, loops(3))
    Limits.set_turns(2)
    pool = %{dir: Path.join(dir, "slots"), size: 3, warm: nil}

    held =
      for {unit, phase} <- Enum.zip(loops(3), [:gate, :turn, :turn]) do
        attrs = %{repo_root: root, changes: [unit], base: "main", owner: Path.rootname(unit)}
        loop = Ash.create!(Loop, attrs, action: :start)
        {:ok, slot} = Slot.take(pool, loop.id)
        loop = Ash.update!(loop, %{worktree: slot}, action: :place)
        Ash.update!(loop, %{phase: phase, phase_at: DateTime.utc_now()}, action: :phase)
      end

    run = waiting_run!(root, "a")
    loop!(root, ["answer", short(run), "use the sku"], bin)
    %{root: root, bin: bin, pool: pool, held: List.last(held), run: run}
  end

  defp frees!(%{bin: bin, held: held}) do
    File.rm!(Path.join([bin, "units", held.owner <> ".service"]))
    Slot.return(held.worktree, "main")
    Ash.update!(held, %{outcome: :converged}, action: :finish)
  end

  defp code_loops(bin), do: Enum.filter(calls(bin), &(&1 =~ "lagrange-loop-"))

  if System.find_executable("flock") == nil, do: @tag(skip: "a pool slot's lock is flock(1)")

  test "the slot that frees goes to the answered run, and the new change waits", %{dir: dir} do
    %{root: root, bin: bin, pool: pool, run: run} = full = full_pool!(dir)

    unit_tick(root, bin, slots: pool)
    assert calls(bin) == []

    frees!(full)
    decision = unit_tick(root, bin, slots: pool)

    assert [call] = calls(bin)
    assert call =~ "lagrange.loop deliver #{short(run)}"
    assert [{"c", reason}] = decision.waiting
    assert reason =~ "1 due to a waiting start"
  end

  if System.find_executable("flock") == nil, do: @tag(skip: "a pool slot's lock is flock(1)")

  test "an answer in its backoff keeps the slot that frees", %{dir: dir} do
    %{root: root, bin: bin, pool: pool, run: run} = full = full_pool!(dir)
    [rec] = Delivery.recorded(root)
    for reason <- ["no route", "no space"], do: Delivery.failed(root, rec, reason)

    frees!(full)
    decision = unit_tick(root, bin, slots: pool)
    assert calls(bin) == []
    assert [{"c", _}] = decision.waiting

    unit_tick(root, bin, slots: pool, now: DateTime.add(DateTime.utc_now(), 61))
    assert [call] = deliveries(bin)
    assert call =~ "deliver #{short(run)}"
    assert code_loops(bin) == []
  end
end
