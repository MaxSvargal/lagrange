defmodule Lagrange.Loop.WatchSliceTest do
  # protects: deployment/FR-349 the watch starts its run units and the staging prepush
  # in lagrange-runs.slice, and the watch's own unit stays out of it
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HostProfile, ServiceUnit, Watch}

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  # A user manager that records each `systemd-run` and the slice it named; a scope runs
  # nothing and answers as a passing gate, a service is marked active.
  defp manager!(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(Path.join(bin, "units"))

    script!(bin, "systemd-run", """
    printf '%s\\n' "$*" >> "#{bin}/systemd-run.calls"
    unit= slice=app.slice scope=
    while [ "$1" != "--" ]; do
      case "$1" in
        --unit) unit=$2; shift ;;
        --unit=*) unit=${1#--unit=} ;;
        --slice) slice=$2; shift ;;
        --slice=*) slice=${1#--slice=} ;;
        --scope) scope=1 ;;
        -p|--setenv|--working-directory) shift ;;
      esac
      shift
    done
    echo "$slice" > "#{bin}/units/$unit.slice"
    if [ -n "$scope" ]; then
      shift
      printf '%s\\n' "$*" >> "#{bin}/scope.argv"
      echo '{"name":"format","status":"ok","findings":[]}'
      exit 0
    fi
    echo active > "#{bin}/units/$unit"
    """)

    script!(bin, "systemctl", """
    for u; do :; done
    case "$*" in
      *Version*) echo 255 ;;
      *MemoryMax*) echo infinity ;;
      *list-units*) ;;
      *"-p Slice"*) cat "#{bin}/units/$u.slice" 2>/dev/null || echo app.slice ;;
      *ActiveState*) cat "#{bin}/units/$u" 2>/dev/null || echo inactive ;;
    esac
    """)

    bin
  end

  defp watch(root, bin, opts \\ []) do
    Watch.tick(
      root,
      [
        base: "main",
        worktrees: Path.join(Path.dirname(root), "worktrees"),
        path: bin <> ":" <> System.get_env("PATH", "")
      ] ++ opts
    )
  end

  defp slice(bin, unit) do
    {out, 0} = System.cmd(Path.join(bin, "systemctl"), ~w(--user show -p Slice --value) ++ [unit])
    String.trim(out)
  end

  defp lines(bin, name),
    do: bin |> Path.join(name) |> File.read!() |> String.split("\n", trim: true)

  @tag scenario: "deployment/FR-349/S2"
  test "a run unit lives in the run slice and the watch unit does not", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    bin = manager!(dir)

    assert watch(root, bin).start == [["c"]]
    [%{loop: loop}] = Watch.live(root)

    [call] = lines(bin, "systemd-run.calls")
    assert call =~ "--unit #{loop.owner} --slice lagrange-runs.slice "
    assert slice(bin, loop.owner) == "lagrange-runs.slice"

    profile =
      HostProfile.load!(root, %{"LAGRANGE_LOOP_HOST" => Path.join(dir, "none.exs"), "HOME" => dir})

    {:ok, file, _} =
      ServiceUnit.write(%{profile | service: :systemd}, %{
        "HOME" => dir,
        "PATH" => bin <> ":" <> System.get_env("PATH", "")
      })

    refute File.read!(file) =~ "Slice="
    assert slice(bin, ServiceUnit.name(profile)) != "lagrange-runs.slice"
  end

  @tag scenario: "deployment/FR-349/S3"
  test "the staging prepush runs in its own scope unit in the run slice", %{dir: dir} do
    root =
      repo!(dir, %{"draft" => unplanned()},
        config:
          "[staging: [host: :staging, quiet_minutes: 0], models: [coder: \"opus\", fallback: \"sonnet\"]]"
      )

    bin = manager!(dir)

    cmd = fn argv, dir, _env ->
      if argv == ["mix", "deps.get"], do: File.mkdir_p!(Path.join(dir, "deps"))
      {"", 0}
    end

    head = git!(root, ["rev-parse", "HEAD"])
    tree = git!(root, ["rev-parse", "HEAD^{tree}"])

    Ash.create!(
      Lagrange.Loop.Store.Event,
      %{repo_root: root, change: "shipped", kind: "landed", data: %{"merge" => head}},
      action: :record
    )

    watch(root, bin, staging: [cmd: cmd, now: DateTime.add(DateTime.utc_now(), 3600)])

    pid = Lagrange.Loop.Staging.grader(root, head)
    assert is_pid(pid)
    ref = Process.monitor(pid)
    assert_receive {:DOWN, ^ref, :process, ^pid, _}, 120_000

    assert [call] = Enum.filter(lines(bin, "systemd-run.calls"), &(&1 =~ "--scope"))

    assert call =~
             ~r/^--user --scope --quiet --collect --slice=lagrange-runs\.slice --unit=lagrange-gate-#{String.slice(head, 0, 12)}-\d+ -- /

    assert [argv] = lines(bin, "scope.argv")
    assert argv =~ "gatehouse.run prepush --base main --json"
    [_, unit] = Regex.run(~r/--unit=(\S+)/, call)
    assert slice(bin, unit) == "lagrange-runs.slice"
    assert Gatehouse.Verdicts.fetch(root, tree, "prepush")["status"] == "ok"
  end
end
