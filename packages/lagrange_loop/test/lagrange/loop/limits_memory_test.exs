defmodule Lagrange.Loop.LimitsMemoryTest do
  # protects: coding-loop/FR-321 with no turn limit set the default is the smaller of the
  # cores and the memory runs may hold over the profile's run_memory, and the runs in
  # flight are counted over every watch's run units on the host.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HostProfile, Limits, Watch}

  @gib 1024 * 1024 * 1024

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  # A user manager whose `lagrange-runs.slice` caps memory at `max` and which lists
  # `others` as live run units beside the ones the `systemd-run` stub started.
  defp manager!(dir, max, others) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(Path.join(bin, "units"))
    for u <- others, do: File.write!(Path.join([bin, "units", u]), "active\n")

    script!(bin, "systemd-run", """
    while [ "$1" != "--" ]; do
      case "$1" in --unit) unit=$2; shift ;; esac
      shift
    done
    echo active > #{bin}/units/$unit
    """)

    script!(bin, "systemctl", """
    case "$*" in
      *Version*) echo 255 ;;
      *MemoryMax*) echo #{max} ;;
      *list-units*)
        for f in #{bin}/units/*; do
          [ -f "$f" ] && [ "$(cat "$f")" = active ] && echo "$(basename "$f").service loaded active running Lagrange"
        done
        echo "lagrange-loop-product.service loaded active running Lagrange loop" ;;
      *ExecStart*)
        echo Id=lagrange-loop-product.service
        echo "ExecStart={ path=mix ; argv[]=mix lagrange.loop watch ; }" ;;
      *ActiveState*) for u; do :; done; cat #{bin}/units/$u 2>/dev/null || echo inactive ;;
    esac
    """)

    bin
  end

  @tag scenario: "coding-loop/FR-321/S1"
  test "memory binds the default", %{dir: dir} do
    profile = Path.join(dir, "loop_host.exs")
    File.write!(profile, "[run_memory: 4 * 1024 * 1024 * 1024]\n")

    {:ok, %HostProfile{run_memory: run_memory}} =
      HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => profile, "HOME" => dir})

    assert run_memory == 4 * @gib
    assert Limits.default(cores: 16, memory: 32 * @gib, run_memory: run_memory) == 8
    assert Limits.default(cores: 4, memory: 32 * @gib, run_memory: run_memory) == 4
    assert Limits.default(cores: 16, memory: @gib, run_memory: run_memory) == 1
    assert Limits.limit(cores: 16, total: 32 * @gib, run_memory: run_memory) == 8

    Limits.set_turns(3)
    assert Limits.limit(cores: 16, total: 32 * @gib, run_memory: run_memory) == 3
  end

  @tag scenario: "coding-loop/FR-321/S1"
  test "a profile without run_memory gives 2 GB a run, and a bad one refuses", %{dir: dir} do
    profile = Path.join(dir, "loop_host.exs")
    env = %{"LAGRANGE_LOOP_HOST" => profile, "HOME" => dir}
    assert {:ok, %{run_memory: run_memory}} = HostProfile.load(dir, env)
    assert run_memory == 2 * @gib

    File.write!(profile, "[run_memory: 0]\n")
    assert {:error, reason} = HostProfile.load(dir, env)
    assert reason =~ "`run_memory`"
  end

  @tag scenario: "coding-loop/FR-321/S3"
  test "the run slice's MemoryMax binds before the host's memory", %{dir: dir} do
    bin = manager!(dir, 14 * @gib, [])

    assert Limits.limit(cores: 16, total: 32 * @gib, path: bin) == 7

    unbounded = manager!(Path.join(dir, "unbounded"), "infinity", [])
    assert Limits.limit(cores: 16, total: 32 * @gib, path: unbounded) == 16
  end

  @tag scenario: "coding-loop/FR-321/S2"
  test "two watches share the limit", %{dir: dir} do
    changes = Map.new(~w(a b c d), &{&1, planned()})
    root = repo!(dir, changes)

    bin =
      manager!(
        dir,
        "infinity",
        ~w(lagrange-loop-0000aaaa lagrange-loop-0000bbbb lagrange-loop-0000cccc)
      )

    Limits.set_turns(4)

    tick = fn ->
      Watch.tick(root,
        base: "main",
        worktrees: Path.join(Path.dirname(root), "worktrees"),
        path: bin <> ":" <> System.get_env("PATH", "")
      )
    end

    assert [_one] = tick.().start
    assert tick.().start == []
  end
end
