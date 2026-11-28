# protects: deployment/FR-457/S1 and S2, the converge leaves the first lane-gate clone checked out with its
# dependencies fetched and compiled, once per lock file, so `lagrange-lane-gate REPO heavy seat` answers on a host
# that has run no gate, and after a run that moved the lock
defmodule LagrangeHost.LoopHostLaneGateWarmTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @bins %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
    "mix" => ~S"""
    #!/bin/sh
    echo "mix $* in $(pwd)" >> "$STUB_LOG"
    case "$1" in
      deps.get) mkdir -p deps ;;
      compile) [ -d deps ] && mkdir -p _build ;;
      gatehouse.heavy | do)
        [ -e "$STUB_MIX_FAILS" ] && { echo "** (Mix) refused by the stub" >&2; exit 1; }
        [ -e mix.exs ] || { echo "** (Mix) Could not find a Mix.Project" >&2; exit 1; }
        [ -d _build ] || { echo "** (Mix) the dependencies are not compiled" >&2; exit 1; }
        [ -e no-seat ] && { echo "** (Mix) mix gatehouse.heavy: no executable named seat" >&2; exit 1; }
        if [ "$1" = gatehouse.heavy ] && [ -e "$STUB_LOCK_MOVED" ]; then
          echo "Unchecked dependencies for environment dev:" >&2
          echo "** (Mix) Can't continue due to errors on dependencies" >&2
          exit 1
        fi
        echo '{"seat":"local","heavy_seats":1}' ;;
    esac
    exit 0
    """,
    "elixir" => ~S|#!/bin/sh
echo "elixir $* in $(pwd)" >> "$STUB_LOG"
echo '{"seat":"local","heavy_seats":1}'
|,
    "systemctl" => ~S|#!/bin/sh
exit 0
|
  }

  defp converge(dir) do
    bin = write_bins(dir, @bins)

    play(
      dir,
      %{
        "lagrange_loop_group" => group(),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_mirror_owner" => user(),
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop", "prepush" => true}],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp seat(dir, args) do
    home = Path.join([dir, "homes", "dev1"])

    System.cmd(Path.join(dir, "bin/lagrange-lane-gate"), ["demo", "heavy" | args],
      stderr_to_stdout: true,
      env: [
        {"HOME", home},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_LOCK_MOVED", Path.join(dir, "lock_moved")},
        {"STUB_MIX_FAILS", Path.join(dir, "mix_fails")},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp setups(dir) do
    dir
    |> Path.join("log")
    |> File.read!()
    |> String.split("\n")
    |> Enum.count(&(&1 =~ ~r|^mix deps.get in .*/lane-gate/demo$|))
  end

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      work = Path.join(dir, "work")
      File.write!(Path.join(work, "mix.exs"), "defmodule Demo.MixProject do\nend\n")
      git(~w(add mix.exs), cd: work)
      git(~w(commit -q -m mix), cd: work)
      git(~w(push -q #{Path.join(dir, "srv/git/demo.git")} develop), cd: work)
      {out, 0} = converge(dir)
      %{first_converge: out}
    end)
  end

  setup context, do: copy(context)

  @tag scenario: "deployment/FR-457/S1"
  test "a fresh check host reports its seat, and only the first clone is checked out", %{
    tmp_dir: dir,
    first_converge: out
  } do
    first = Path.join(dir, "homes/dev1/lane-gate/demo")
    assert File.exists?(Path.join(first, "mix.exs")), out
    assert File.dir?(Path.join(first, "_build")), out
    refute File.exists?(Path.join(dir, "homes/dev1/lane-gate/demo-2/mix.exs")), out

    assert {report, 0} = seat(dir, ~w(seat --json))
    assert report =~ ~s("seat":"local"), report
    assert setups(dir) == 1

    assert {out, 0} = converge(dir)
    assert out =~ ~r/changed=0/, out
    assert setups(dir) == 1
  end

  @tag scenario: "deployment/FR-457/S2"
  test "a seat answers after a run that moved the lock", %{tmp_dir: dir} do
    File.touch!(Path.join(dir, "lock_moved"))

    assert {report, 0} = seat(dir, ~w(seat --json))
    assert report =~ ~s("seat":"local"), report

    assert File.read!(Path.join(dir, "log")) =~
             "mix do deps.loadpaths --no-deps-check + gatehouse.heavy seat"
  end

  defp built!(dir) do
    ebin = Path.join(dir, "homes/dev1/lane-gate/demo/_build/test/lib/gatehouse/ebin")
    File.mkdir_p!(ebin)
    ebin
  end

  # The log lines a call added, after the converge's.
  defp calls(dir, fun) do
    log = Path.join(dir, "log")
    before = File.read!(log)
    result = fun.()

    {result,
     log |> File.read!() |> String.replace_prefix(before, "") |> String.split("\n", trim: true)}
  end

  @tag scenario: "deployment/FR-567/S1"
  test "a built clone answers the seat report without a mix call", %{tmp_dir: dir} do
    ebin = built!(dir)
    File.touch!(Path.join(dir, "mix_fails"))

    assert {{report, 0}, calls} = calls(dir, fn -> seat(dir, ~w(seat --json)) end)
    assert report =~ ~s("seat":"local"), report
    refute Enum.any?(calls, &String.starts_with?(&1, "mix ")), Enum.join(calls, "\n")
    assert [call] = calls
    assert call =~ "elixir -pa #{ebin} -e IO.puts(JSON.encode!(Gatehouse.HeavyRun.Seat.report()))"
    assert String.ends_with?(call, " in #{Path.join(dir, "homes/dev1/lane-gate/demo")}"), call

    assert {{_text, 0}, [call]} = calls(dir, fn -> seat(dir, ~w(seat)) end)
    assert call =~ "Gatehouse.HeavyRun.Seat.text(Gatehouse.HeavyRun.Seat.report())", call
  end

  @tag scenario: "deployment/FR-567/S2"
  test "an unbuilt clone, and every other verb, takes the mix path", %{tmp_dir: dir} do
    assert {{_report, 0}, calls} = calls(dir, fn -> seat(dir, ~w(seat --json)) end)
    assert Enum.any?(calls, &(&1 =~ "mix gatehouse.heavy seat --json")), Enum.join(calls, "\n")

    built!(dir)

    for args <- [~w(status), ~w(seat --install)] do
      assert {_out, [call | _]} = calls(dir, fn -> seat(dir, args) end)
      assert call =~ "mix gatehouse.heavy #{Enum.join(args, " ")}", call
    end
  end

  # The first clone left at a commit of its own, from before the `seat` subcommand (the stub's `no-seat` file), and
  # the mirror's tip.
  defp stale!(dir) do
    clone = Path.join(dir, "homes/dev1/lane-gate/demo")
    tip = String.trim(git(~w(rev-parse origin/develop), cd: clone))
    git(~w(checkout -q --detach), cd: clone)
    File.write!(Path.join(clone, "no-seat"), "")
    git(~w(add no-seat), cd: clone)
    git(~w(commit -q -m stale), cd: clone)
    {clone, tip}
  end

  defp head(clone), do: String.trim(git(~w(rev-parse HEAD), cd: clone))

  describe "coding-loop/FR-771/S1" do
    @describetag scenario: "coding-loop/FR-771/S1"

    test "an old first clone moves to the mirror's tip and answers", %{tmp_dir: dir} do
      {clone, tip} = stale!(dir)

      assert {report, 0} = seat(dir, ~w(seat --json))
      assert [json | _] = report |> String.split("\n", trim: true) |> Enum.reverse()
      assert {:ok, %{"seat" => _}} = JSON.decode(json), report
      refute report =~ "no executable named seat", report
      assert head(clone) == tip
    end
  end

  describe "coding-loop/FR-771/S2" do
    @describetag scenario: "coding-loop/FR-771/S2"

    test "a held first clone is not moved and answers with the status fields", %{tmp_dir: dir} do
      {clone, _tip} = stale!(dir)
      stale = head(clone)
      lock = Path.join(dir, "homes/dev1/loops/logs/lane-gate-demo-1.lock")
      File.mkdir_p!(lock)
      File.write!(Path.join(lock, "pid"), System.pid())

      assert {report, 0} = seat(dir, ~w(seat --json))
      assert head(clone) == stale
      assert [json | _] = report |> String.split("\n", trim: true) |> Enum.reverse()
      assert {:ok, answer} = JSON.decode(json), report

      for field <- ~w(seat cpus load ceiling heavy_seats held queued durations),
          do: assert(Map.has_key?(answer, field), report)
    end
  end
end
