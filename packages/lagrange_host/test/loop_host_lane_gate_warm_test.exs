# protects: deployment/FR-544/S1 and S2, a built first clone answers a seat report from its gatehouse beams with no mix call; deployment/FR-457/S1 and S2, the converge leaves the first lane-gate clone checked out with its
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
      deps.get) [ -e deps-fail ] && exit 1; mkdir -p deps ;;
      compile) [ -d deps ] && mkdir -p _build ;;
      gatehouse.heavy | do)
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
    "elixir" => ~S"""
    #!/bin/sh
    echo "elixir $* in $(pwd)" >> "$STUB_LOG"
    echo '{"seat":"local","heavy_seats":1}'
    """,
    "mix-real" => ~S|#!/bin/sh
echo "real $1" >> "$STUB_LOG"
exec "$(dirname "$0")/mix" "$@"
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
        "lagrange_loop_key_owner" => user(),
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_mix_real" => Path.join(bin, "mix-real"),
        "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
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

    # The setup runs the host's own mix, not the account's `mix` on PATH (the lagrange-mix shim on a loop host).
    assert File.read!(Path.join(dir, "log")) =~ ~r/^real deps.get$/m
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

  @tag scenario: "deployment/FR-544/S1"
  test "a built clone answers the seat report without a mix call", %{tmp_dir: dir} do
    first = Path.join(dir, "homes/dev1/lane-gate/demo")
    File.mkdir_p!(Path.join(first, "_build/test/lib/gatehouse/ebin"))
    File.touch!(Path.join(dir, "lock_moved"))
    before = File.read!(Path.join(dir, "log"))

    assert {report, 0} = seat(dir, ~w(seat --json))
    assert report =~ ~s("seat":"local"), report

    calls = File.read!(Path.join(dir, "log")) |> String.replace_prefix(before, "")
    assert calls =~ ~r|^elixir -pa .*gatehouse/ebin -e .*Seat.report|m, calls
    refute calls =~ ~r/^mix /m, calls
  end

  @tag scenario: "deployment/FR-544/S2"
  test "an unbuilt clone and the other verbs take the mix path", %{tmp_dir: dir} do
    assert {_, 0} = seat(dir, ~w(seat --json))
    assert File.read!(Path.join(dir, "log")) =~ "mix gatehouse.heavy seat --json"

    File.mkdir_p!(Path.join(dir, "homes/dev1/lane-gate/demo/_build/test/lib/gatehouse/ebin"))
    assert {_, 0} = seat(dir, ~w(status))
    assert File.read!(Path.join(dir, "log")) =~ "mix gatehouse.heavy status"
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

  # The stale clone's own commit also moves mix.lock, and its deps carry the hash of that lock.
  defp stale_lock!(dir) do
    {clone, tip} = stale!(dir)
    File.write!(Path.join(clone, "mix.lock"), "%{old: 1}\n")
    git(~w(commit -q -a -m old-lock), cd: clone)
    File.mkdir_p!(Path.join(clone, "deps"))
    File.write!(Path.join(clone, "deps/.lock-hash"), git(~w(hash-object mix.lock), cd: clone))
    {clone, tip}
  end

  defp lock_hash(clone) do
    with {:ok, hash} <- File.read(Path.join(clone, "deps/.lock-hash")),
         do: {:ok, String.trim(hash)}
  end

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

    test "a move that changes the lock leaves the deps' lock hash naming the lock it fetched", %{
      tmp_dir: dir
    } do
      {clone, tip} = stale_lock!(dir)

      assert {_, 0} = seat(dir, ~w(seat --json))
      assert head(clone) == tip
      assert lock_hash(clone) == {:ok, git(~w(hash-object mix.lock), cd: clone)}
    end

    test "a failed fetch after the move drops the lock hash, so the next run fetches", %{
      tmp_dir: dir
    } do
      {clone, tip} = stale_lock!(dir)
      File.touch!(Path.join(clone, "deps-fail"))

      assert {_, 0} = seat(dir, ~w(seat --json))
      assert head(clone) == tip
      assert lock_hash(clone) == {:error, :enoent}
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
