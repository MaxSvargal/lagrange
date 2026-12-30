# protects: `lagrange-lane-gate REPO files:PATH[:LINE],...` runs exactly the named test files in a seat, each in the
# directory that holds its test/, and prints only their failures and one summary line
# (deployment/FR-1623, testing/FR-1593); its cost is keyed on its kind and recorded (testing/FR-1571/S4)
defmodule LagrangeHost.LoopHostLaneGateFilesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.ChildEnv

  @moduletag :flock
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @gate Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-lane-gate")

  @git_env [
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@localhost"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@localhost"},
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"}
  ]

  @bins %{
    "mix" => ~S"""
    #!/bin/sh
    [ "$1" = deps.get ] && { echo "Resolving Hex dependencies"; exit 0; }
    echo "mix $* in ${PWD##*/} deps ${MIX_DEPS_PATH:-none} env ${MIX_ENV:-none}" >> "$STUB_LOG"
    echo "Compiling 3 files (.ex)"
    echo "warning: a compile warning"
    case "$*" in
      *ok_test.exs) sleep 1 ;;
      *stale_test.exs*)
        if [ -e _build/test/lib/demo/stale ]; then
          printf '== Compilation error in file lib/auth_event.ex ==\n** (UndefinedFunctionError) boom\n'; exit 1
        fi ;;
      *red_test.exs*) printf '== Compilation error in file lib/red.ex ==\n** (CompileError) boom\n'; exit 1 ;;
      *boom_test.exs*) echo "** (CompileError) test/boom_test.exs:1: boom"; exit 1 ;;
      *dropped_test.exs*) echo "FATAL 3D000 (invalid_catalog_name) database \"lagrange_test_1_ab_x\" does not exist"; exit 0 ;;
      *none_test.exs*) printf "\nFinished in 0.0 seconds\n0 tests, 0 failures\n"; exit 0 ;;
      *excluded_test.exs*) printf "\nFinished in 0.0 seconds\n2 tests, 0 failures, 2 excluded\n"; exit 0 ;;
      *modern_test.exs*) printf "\nFinished in 0.0 seconds\nResult: 3 passed (1 doctest, 2 tests)\n"; exit 0 ;;
      *modern_empty_test.exs*) printf "\nFinished in 0.0 seconds\nResult: 0 tests, 2 excluded\n"; exit 0 ;;
      *fail_test.exs*)
        printf '..\n\n  1) test it fails (Demo.FailTest)\n     test/fail_test.exs:5\n'
        printf '     Assertion with == failed\n\n     code: assert 1 == 2\n\n'
        printf 'Finished in 0.1 seconds (0.1s async, 0.0s sync)\n1 doctest, 2 tests, 1 failure\n'
        exit 2 ;;
    esac
    printf '...\nFinished in 0.1 seconds (0.1s async, 0.0s sync)\n3 tests, 0 failures\n'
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
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    work = Path.join(dir, "work")

    files = ~w(packages/a/test/ok_test.exs packages/a/test/fail_test.exs test/boom_test.exs
                   test/dropped_test.exs test/none_test.exs test/excluded_test.exs
                   test/modern_test.exs test/modern_empty_test.exs)

    for file <- files do
      File.mkdir_p!(Path.dirname(Path.join(work, file)))
      File.write!(Path.join(work, file), "x\n")
    end

    git(dir, ["init", "-q", "-b", "main", work])
    git(dir, ["-C", work, "add", "-A"])
    git(dir, ["-C", work, "commit", "-q", "-m", "one"])
    git(dir, ["clone", "-q", "--bare", work, Path.join(dir, "mirror.git")])
    git(dir, ["clone", "-q", Path.join(dir, "mirror.git"), Path.join(dir, "clone")])
    File.mkdir_p!(Path.join(dir, "clone/deps"))
    File.write!(Path.join(work, "test/new_test.exs"), "y\n")
    git(dir, ["-C", work, "add", "-A"])
    git(dir, ["-C", work, "commit", "-q", "-m", "two"])
    git(dir, ["-C", work, "bundle", "create", "-q", Path.join(dir, "b.bundle"), "main~1..main"])

    File.write!(Path.join(dir, "gate.env"), """
    LANE_GATE_LOGS=#{Path.join(dir, "logs")}
    LANE_GATE_CLONE=#{Path.join(dir, "clone")}
    LANE_GATE_AS=#{Path.join(bin, "as")}
    LANE_GATE_SEATS=1
    LANE_GATE_POLL_S=1
    """)

    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1234\n")
    File.write!(Path.join(dir, "stub.log"), "")
    :ok
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, env: @git_env, stderr_to_stdout: true)
    out
  end

  defp gate(dir, gate) do
    System.cmd(
      "sh",
      ["-c", ~S|exec bash "$0" demo "$1" < "$2"|, @gate, gate, Path.join(dir, "b.bundle")],
      stderr_to_stdout: true,
      env:
        @git_env ++
          [
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
            {"STUB_LOG", Path.join(dir, "stub.log")},
            {"XDG_STATE_HOME", Path.join(dir, "state")},
            {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "gate.env")},
            {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
            {"MIX_DEPS_PATH", nil},
            {"MIX_ENV", nil}
          ]
    )
  end

  # A further run of a test: a gate nested in a seat books that seat's CPU as the cost of its first run.
  defp again(dir, gate) do
    File.rm(Path.join(cost_dir(dir), "runs"))
    gate(dir, gate)
  end

  @tag scenario: ["deployment/FR-1623/S1", "testing/FR-1593/S1"]
  test "the named files run in the directories that hold their test/, a line where given", %{
    tmp_dir: dir
  } do
    {out, status} =
      gate(
        dir,
        "files:packages/a/test/ok_test.exs,packages/a/test/fail_test.exs:5,test/boom_test.exs"
      )

    assert status == 1, out
    assert out =~ ~r/^lane-gate: seat 1 of demo runs tree [0-9a-f]+ /m, out

    assert File.read!(Path.join(dir, "stub.log")) ==
             "mix test test/ok_test.exs test/fail_test.exs:5 in a deps #{Path.join(dir, "clone/deps")} env test\n" <>
               "mix test test/boom_test.exs in clone deps none env test\n"
  end

  @tag scenario: "deployment/FR-1623/S2"
  test "the output is the failures, a run with no summary, and one summary line", %{tmp_dir: dir} do
    {out, _status} = gate(dir, "files:packages/a/test/fail_test.exs,test/boom_test.exs")

    assert out =~ "  1) test it fails (Demo.FailTest)\n     test/fail_test.exs:5\n", out
    assert out =~ "     code: assert 1 == 2\n", out

    assert out =~
             "** (CompileError) test/boom_test.exs:1: boom\nfiles: . printed no test summary\n",
           out

    assert [summary] = Regex.scan(~r/^files: \d+ tests.*$/m, out), out
    assert summary == ["files: 3 tests, 1 failures in 2 directories, exit 1"]
    refute out =~ "Resolving Hex dependencies", out
    refute out =~ "Finished in", out

    {green, 0} = again(dir, "files:packages/a/test/ok_test.exs")
    refute green =~ "warning: a compile warning", green
    assert green =~ ~r/\nfiles: 3 tests, 0 failures in 1 directories, exit 0\n/, green
  end

  @tag scenario: ["deployment/FR-9182/S1", "deployment/FR-9182/S2"]
  test "a run with no summary or no test run fails though mix exits 0", %{tmp_dir: dir} do
    {out, 1} = gate(dir, "files:test/dropped_test.exs")
    assert out =~ "does not exist\nfiles: . printed no test summary\n", out
    assert out =~ ~r/\nfiles: 0 tests, 0 failures in 1 directories, exit 1\n/, out

    {out, 1} = again(dir, "files:test/none_test.exs")
    assert out =~ ~r/\nfiles: 0 tests, 0 failures in 1 directories, exit 1\n/, out

    {out, 1} = again(dir, "files:test/excluded_test.exs:9")
    assert out =~ ~r/\nfiles: 2 tests, 0 failures in 1 directories, exit 1\n/, out

    {out, 0} = again(dir, "files:packages/a/test/ok_test.exs,test/excluded_test.exs")
    assert out =~ ~r/\nfiles: 5 tests, 0 failures in 2 directories, exit 0\n/, out

    {out, 1} = again(dir, "files:test/modern_empty_test.exs")
    assert out =~ ~r/\nfiles: 0 tests, 0 failures in 1 directories, exit 1\n/, out

    {out, 0} = again(dir, "files:test/modern_test.exs")
    refute out =~ "printed no test summary", out
    assert out =~ ~r/\nfiles: 3 tests, 0 failures in 1 directories, exit 0\n/, out
  end

  @tag scenario: ["deployment/FR-1623/S3", "testing/FR-1593/S2"]
  test "a list that names no test file inside the tree is refused before any seat", %{
    tmp_dir: dir
  } do
    for {list, said} <- [
          {"", "names no list of test files"},
          {"packages/a/test/a_test.exs,,test/b_test.exs", "names no list of test files"},
          {"packages/a/test/*_test.exs", "names no list of test files"},
          {"lib/a.ex", "is not a test file"},
          {"../a/test/x_test.exs", "is not a path inside the tree"},
          {"/abs/test/x_test.exs", "is not a path inside the tree"},
          {"src/x_test.exs", "is not under a test/ directory"},
          {"test/x_test.exs:five", "the line of a test file is a number"}
        ] do
      assert {out, 2} = gate(dir, "files:" <> list)
      assert out =~ said, "#{list}: #{out}"
      refute out =~ "lane-gate: seat", out
    end

    assert File.read!(Path.join(dir, "stub.log")) == ""
  end

  # guards: deployment/FR-1623 a contract test the consumer's own mix.exs names is refused by the seat.
  test "a file in the test_paths of mix.exs runs, one outside them is refused", %{tmp_dir: dir} do
    project(
      dir,
      ~s|[app: :demo, version: "0.1.0", test_paths: ["test", "openspec/changes/a/contract"]]|
    )

    {out, 0} = gate(dir, "files:openspec/changes/a/contract/a_test.exs:3")
    assert out =~ ~r/\nfiles: 3 tests, 0 failures in 1 directories, exit 0\n/, out

    assert File.read!(Path.join(dir, "stub.log")) =~
             "mix test openspec/changes/a/contract/a_test.exs:3 in clone "

    File.write!(Path.join(dir, "stub.log"), "")
    {out, 2} = again(dir, "files:openspec/changes/b/contract/b_test.exs")
    assert out =~ "openspec/changes/b/contract/b_test.exs is not under a test/ directory", out
    refute File.read!(Path.join(dir, "stub.log")) =~ "mix test"
  end

  # guards: deployment/FR-1623 a beam another tree left in the seat's build is told as a red of the lane.
  test "a compile error on a stale build is rebuilt and run once more", %{tmp_dir: dir} do
    project(dir, ~s|[app: :demo, version: "0.1.0"]|)
    build = Path.join(dir, "clone/_build/test/lib")
    for app <- ~w(demo ash), do: File.mkdir_p!(Path.join(build, app))
    for app <- ~w(demo ash), do: File.write!(Path.join([build, app, "stale"]), "")

    {out, 0} = gate(dir, "files:test/stale_test.exs")
    assert out =~ "files: . met a stale build of the seat; the seat rebuilt it", out
    assert out =~ ~r/\nfiles: 3 tests, 0 failures in 1 directories, exit 0\n/, out
    refute out =~ "Compilation error", out
    assert File.exists?(Path.join(build, "ash/stale"))

    File.write!(Path.join(dir, "stub.log"), "")
    {out, 1} = again(dir, "files:test/red_test.exs")
    assert out =~ "files: . does not compile on a clean build either", out
    assert out =~ "== Compilation error in file lib/red.ex ==", out
    assert [_, _] = Regex.scan(~r/^mix test /m, File.read!(Path.join(dir, "stub.log")))
  end

  # guards: deployment/FR-1623 a compile cut short writes beams and no manifest; `use` then loads the old beam.
  test "a build with beams and no compile manifest starts from empty", %{tmp_dir: dir} do
    File.rm!(Path.join(dir, "bin/mix"))
    old = Path.join(dir, "old")
    write(old, "mix.exs", mix_exs())
    write(old, "lib/section.ex", section("[]"))
    {_, 0} = System.cmd("mix", ["compile"], cd: old, env: ChildEnv.env([{"MIX_ENV", "test"}]))
    build = Path.join(dir, "clone/_build/test/lib/demo")
    :ok = Gatehouse.Tree.clone(Path.join(old, "_build/test/lib/demo"), build)
    File.rm!(Path.join(build, ".mix/compile.elixir"))

    work = Path.join(dir, "work")
    write(work, "lib/section.ex", section("[:organizations]"))

    write(
      work,
      "lib/a_user.ex",
      "defmodule Demo.User do\n  use Demo.Section, organizations: true\nend\n"
    )

    project(dir, nil)

    {out, status} = gate(dir, "precommit")
    assert status == 0, out
    assert out =~ "_build/test/lib/demo holds beams and no compile manifest", out
    assert File.regular?(Path.join(build, ".mix/compile.elixir"))
  end

  # guards: deployment/FR-12276 a build linked into a deps cache that is gone fails every later compile of the seat.
  @tag scenario: "deployment/FR-12276/S1"
  test "a build linked to deps outside the seat reads its own", %{tmp_dir: dir} do
    clone = Path.join(dir, "clone")
    lib = Path.join(clone, "_build/test/lib")
    write(clone, "deps/html/priv/static/html.js", "own")
    write(clone, "deps/live/include/live.hrl", "own")
    write(dir, "cache/deps-new/deps/live/include/live.hrl", "cached")
    write(dir, "shared/priv/kept.txt", "kept")
    for app <- ~w(html live local), do: File.mkdir_p!(Path.join(lib, app))
    File.ln_s!(Path.join(dir, "cache/deps-gone/deps/html/priv"), Path.join(lib, "html/priv"))
    File.ln_s!(Path.join(dir, "cache/deps-new/deps/live/include"), Path.join(lib, "live/include"))
    File.ln_s!(Path.join(dir, "shared/priv"), Path.join(lib, "local/priv"))
    project(dir, nil)

    {out, _} = gate(dir, "precommit")

    assert out =~ "lane-gate: 2 links of the build led to deps outside this seat", out
    assert File.read!(Path.join(lib, "html/priv/static/html.js")) == "own"
    assert File.read!(Path.join(lib, "live/include/live.hrl")) == "own"
    assert File.read_link!(Path.join(lib, "html/priv")) == "../../../../deps/html/priv"
    assert File.read!(Path.join(lib, "local/priv/kept.txt")) == "kept"
    refute elem(gate(dir, "precommit"), 0) =~ "led to deps outside this seat"
  end

  defp section(options) do
    """
    defmodule Demo.Section do
      defmacro __using__(opts) do
        Keyword.validate!(opts, #{options})
        nil
      end
    end
    """
  end

  defp write(root, path, text) do
    File.mkdir_p!(Path.dirname(Path.join(root, path)))
    File.write!(Path.join(root, path), text)
  end

  defp mix_exs(config \\ ~s|[app: :demo, version: "0.1.0", aliases: [precommit: ["compile"]]]|) do
    """
    defmodule Demo.MixProject do
      use Mix.Project

      def project do
        #{config}
      end

      def cli, do: [preferred_envs: [precommit: :test]]
    end
    """
  end

  defp project(dir, config) do
    work = Path.join(dir, "work")

    File.write!(Path.join(work, "mix.exs"), if(config, do: mix_exs(config), else: mix_exs()))

    File.write!(Path.join(work, ".gitignore"), "_build\ndeps\n")
    git(dir, ["-C", work, "add", "-A"])
    git(dir, ["-C", work, "commit", "-q", "-m", "a project"])
    git(dir, ["-C", work, "bundle", "create", "-q", Path.join(dir, "b.bundle"), "main~2..main"])
  end

  defp cost_dir(dir), do: Path.join(dir, "logs/lane-gate-demo-cost")

  @tag scenario: "testing/FR-1571/S4"
  test "a run costs the median of its gate, else of its kind without outliers, else a light 2", %{
    tmp_dir: dir
  } do
    File.mkdir_p!(Path.join(cost_dir(dir), "admitted"))
    File.write!(Path.join(cost_dir(dir), "admitted/full"), "prepush 1000 #{System.pid()}\n")

    rows = [
      "precommit-step:precommit 14578.3 1343",
      "precommit-step:credo 30 10",
      "precommit-step:format 40 10",
      "files:test/a_test.exs 15 10",
      "files:test/b_test.exs 25 10",
      "files:test/c_test.exs 300 10",
      "precommit 310 100",
      "precommit 330 100",
      "precommit 0 0"
    ]

    for {history, gate, cost} <- [
          {rows, "precommit", "3.2"},
          {rows, "precommit-step:credo", "3"},
          {rows, "precommit-step:precommit", "3.5"},
          {rows, "files:test/new_test.exs", "2"},
          {rows, "files:test/a_test.exs", "1.5"},
          {rows -- ["files:test/a_test.exs 15 10", "files:test/b_test.exs 25 10"],
           "files:test/new_test.exs", "30"},
          {[], "files:test/new_test.exs", "2"},
          {["precommit 310 100"], "mix:" <> Base.url_encode64("a:test", padding: false), "2"}
        ] do
      File.write!(Path.join(cost_dir(dir), "runs"), Enum.map_join(history, &"#{&1}\n"))
      {out, 75} = gate(dir, gate)
      assert out =~ "cost #{cost} of #{gate} does not fit", "#{gate}: #{out}"
    end

    assert File.read!(Path.join(dir, "stub.log")) == ""
  end

  @tag scenario: "testing/FR-1571/S4"
  test "a files run records its cost", %{tmp_dir: dir} do
    {_out, 0} = gate(dir, "files:packages/a/test/ok_test.exs")

    assert [_cpu, wall] =
             cost_dir(dir)
             |> Path.join("runs")
             |> File.read!()
             |> String.split()
             |> then(fn ["files:packages/a/test/ok_test.exs" | rest] -> rest end)

    assert String.to_integer(wall) >= 0
  end
end
