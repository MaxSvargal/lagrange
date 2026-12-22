# protects: deployment/FR-9361 a seat's build in memory compiles every dependency wherever its deps directory lies: Mix's relative include link resolves from the build tmpfs for a deps directory in the clone, in the account's home and elsewhere on the host; a tree that tracks a _build link into another seat's build never reads, writes or keeps that build
defmodule LagrangeHost.LoopHostLaneGateBuildLinksTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [git: 1, git: 2, user: 0, write_bins: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @gate Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-lane-gate")
  @shm "/dev/shm/lagrange-lane-build-links-#{System.pid()}"

  # Links a dep's include as Mix does, by a path relative to the logical build path, and compiles against the link.
  @build ~S"""
  dep = Path.join(System.fetch_env!("STUB_DEPS"), "inc_dep")

  for dir <- [".", "packages/p"] do
    build = Path.join([File.cwd!(), dir, "_build/test/lib/inc_dep"]) |> Path.expand()
    File.mkdir_p!(Path.join(build, "ebin"))
    Mix.Utils.symlink_or_copy(Path.join(dep, "include"), Path.join(build, "include"))
    args = ["-I", Path.join(build, "include"), "-o", Path.join(build, "ebin")]
    {out, status} = System.cmd("erlc", args ++ [Path.join(dep, "src/inc_dep.erl")], stderr_to_stdout: true)
    IO.puts("dep build in #{dir}: #{status} #{out}")
    if status != 0, do: System.halt(1)
  end

  IO.puts("Finished in 0.1 seconds (0.1s async, 0.0s sync)\n3 tests, 0 failures")
  """

  @bins %{
    "mix" => ~S"""
    #!/bin/sh
    [ "$1" = deps.get ] && exit 0
    exec elixir "$STUB_BUILD"
    """,
    "systemd-run" => ~S"""
    #!/bin/sh
    while [ "${1#--}" != "$1" ]; do
      case "$1" in
        --working-directory=*) cd "${1#--working-directory=}" ;;
        --setenv=*) export "${1#--setenv=}" ;;
      esac
      shift
    done
    exec "$@"
    """,
    "systemctl" => "#!/bin/sh\nexit 0\n",
    "as" => ~S"""
    #!/bin/sh
    while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
    exec "$@"
    """
  }

  setup %{tmp_dir: dir} do
    shm = Path.join(@shm, Path.basename(dir))
    File.mkdir_p!(Path.join(shm, "build"))
    on_exit(fn -> File.rm_rf!(@shm) end)

    bin = write_bins(dir, @bins)
    File.write!(Path.join(dir, "build.exs"), @build)
    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1234\n")

    File.write!(Path.join(dir, "gate.env"), """
    LANE_GATE_LOGS=#{Path.join(dir, "logs")}
    LANE_GATE_CLONE=#{clone(dir)}
    LANE_GATE_AS=#{Path.join(bin, "as")}
    LANE_GATE_SEATS=1
    LANE_GATE_POLL_S=1
    LANE_GATE_BUILD_TMPFS=#{Path.join(shm, "build")}
    LANE_GATE_BUILD_MARGIN_MB=1
    """)

    %{shm: shm, own: Path.join(shm, "build/#{user()}-demo-1")}
  end

  defp clone(dir), do: Path.join(dir, "home/lane-gate/demo")

  # A mirror, seat 1's clone at its base and a bundle of one commit on top; `links` are tracked by the base.
  defp seed(dir, links \\ %{}) do
    work = Path.join(dir, "work")
    git(["init", "-q", "-b", "main", work])

    for file <- ["test/ok_test.exs", "packages/p/mix.exs"] do
      File.mkdir_p!(Path.dirname(Path.join(work, file)))
      File.write!(Path.join(work, file), "x\n")
    end

    for {link, target} <- links do
      File.mkdir_p!(Path.dirname(Path.join(work, link)))
      File.ln_s!(target, Path.join(work, link))
    end

    git(["add", "-A"], cd: work)
    git(["commit", "-q", "-m", "one"], cd: work)
    git(["clone", "-q", "--bare", work, Path.join(dir, "mirror.git")])
    git(["clone", "-q", Path.join(dir, "mirror.git"), clone(dir)])
    git(["commit", "-q", "--allow-empty", "-m", "two"], cd: work)
    git(["bundle", "create", "-q", Path.join(dir, "b.bundle"), "main~1..main"], cd: work)
  end

  defp dep(deps) do
    for sub <- ["include", "src"], do: File.mkdir_p!(Path.join([deps, "inc_dep", sub]))
    File.write!(Path.join(deps, "inc_dep/include/inc_dep.hrl"), "-define(ANSWER, 42).\n")

    File.write!(Path.join(deps, "inc_dep/src/inc_dep.erl"), """
    -module(inc_dep).
    -include("inc_dep.hrl").
    -export([answer/0]).
    answer() -> ?ANSWER.
    """)

    deps
  end

  defp gate(dir, deps) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|exec bash "$0" demo files:test/ok_test.exs < "$1"|,
        @gate,
        Path.join(dir, "b.bundle")
      ],
      stderr_to_stdout: true,
      env: [
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_BUILD", Path.join(dir, "build.exs")},
        {"STUB_DEPS", deps},
        {"XDG_STATE_HOME", Path.join(dir, "state")},
        {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "gate.env")},
        {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
        {"MIX_DEPS_PATH", nil},
        {"MIX_ENV", nil}
      ]
    )
  end

  defp assert_built(dir, deps, own) do
    {out, status} = gate(dir, dep(deps))
    assert status == 0, out
    assert out =~ "lane-gate: seat 1 of demo builds in #{own}\n", out

    for build <- ["_build", "packages/p/_build"] do
      assert String.starts_with?(File.read_link!(Path.join(clone(dir), build)), own <> "/")

      assert File.exists?(Path.join([clone(dir), build, "test/lib/inc_dep/ebin/inc_dep.beam"])),
             out
    end
  end

  test "a dep of the deps directory in the clone builds in memory", %{tmp_dir: dir, own: own} do
    seed(dir)
    assert_built(dir, Path.join(clone(dir), "deps"), own)
  end

  test "a dep of a deps directory in the home of the account builds in memory", %{
    tmp_dir: dir,
    own: own
  } do
    seed(dir)
    assert_built(dir, Path.join(dir, "home/.cache/lagrange-mix/local/deps-1/deps"), own)
  end

  test "a dep of a deps directory elsewhere on the host builds in memory", %{
    tmp_dir: dir,
    shm: shm,
    own: own
  } do
    seed(dir)
    assert_built(dir, Path.join(shm, "deps"), own)
  end

  test "a build of the layout before the clone path is removed", %{tmp_dir: dir, own: own} do
    File.mkdir_p!(Path.join(own, "_build/test/old"))
    seed(dir)
    assert_built(dir, Path.join(clone(dir), "deps"), own)
    refute File.exists?(Path.join(own, "_build"))
  end

  test "with no room for the last build the seat builds in directories on disk", %{
    tmp_dir: dir,
    own: own
  } do
    seed(dir)
    deps = dep(Path.join(clone(dir), "deps"))
    {out, 0} = gate(dir, deps)
    assert out =~ "builds in #{own}\n", out

    File.write!(Path.join(dir, "logs/lane-gate-demo-1.build-kb"), "999999999999\n")
    for log <- Path.wildcard(Path.join(dir, "logs/lane-gate-demo-green/*")), do: File.rm!(log)
    {out, status} = gate(dir, deps)

    assert status == 0, out
    assert out =~ "lane-gate: seat 1 of demo builds on disk:", out
    refute File.exists?(own)

    for build <- ["_build", "packages/p/_build"] do
      assert File.lstat!(Path.join(clone(dir), build)).type == :directory
      assert File.exists?(Path.join([clone(dir), build, "test/lib/inc_dep/ebin/inc_dep.beam"]))
    end
  end

  test "a tracked link into the build of another seat is replaced and that build stays as it was",
       %{
         tmp_dir: dir,
         shm: shm,
         own: own
       } do
    other = Path.join(shm, "build/#{user()}-demo-3")
    kept = Path.join(other, "packages/p/_build/test/kept")
    File.mkdir_p!(Path.dirname(kept))
    File.write!(kept, "seat 3\n")

    seed(dir, %{
      "packages/p/_build" => Path.join(other, "packages/p/_build"),
      "packages/gone/_build" => Path.join(other, "packages/gone/_build")
    })

    {out, status} = gate(dir, dep(Path.join(clone(dir), "deps")))

    assert status == 0, out

    assert File.exists?(
             Path.join(own <> clone(dir), "packages/p/_build/test/lib/inc_dep/ebin/inc_dep.beam")
           ),
           out

    assert File.ls!(Path.join(other, "packages/p/_build/test")) == ["kept"]
    assert File.ls!(Path.join(other, "packages")) == ["p"]

    for link <- ["packages/p/_build", "packages/gone/_build"],
        do: assert({:error, :enoent} = File.read_link(Path.join(clone(dir), link)))
  end
end
