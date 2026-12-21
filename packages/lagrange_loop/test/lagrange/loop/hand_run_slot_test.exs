defmodule Lagrange.Loop.HandRunSlotTest do
  # protects: coding-loop/FR-553 a run started outside the watch takes a slot of the
  # limit or waits for one, and runs in a unit of the run slice the watch counts.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the commands run mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Limits
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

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
    printf '%s %s\\n' "${LAGRANGE_PATH:-none}" "${MIX_BUILD_ROOT:-none}" >> #{bin}/systemd-run.env
    ext=service
    while [ $# -gt 0 ] && [ "$1" != "--" ]; do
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

  defp unit_tick(root, bin), do: tick(root, start: :unit, path: host_path(bin))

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
    assert File.read!(Path.join(bin, "systemd-run.env")) =~ "#{runtime} #{runtime}.build\n"
  end
end
