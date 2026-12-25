# protects: verification/FR-1101 FR-1290 gates/FR-1995 - the shipped pre-commit hook
# formats a fully staged Elixir file, formats a partly staged one in the
# index alone, never stages an unstaged edit, and
# starts no `mix` when no Elixir file is staged; its `mix format` compiles
# nothing (`format-a-commit-without-compiling-the-dev-env`); it formats,
# checks and stages only the formatter's inputs, in a merge commit too, and
# commits every other staged file as staged.
# protects: testing/FR-2141 FR-2142 gates/FR-1997 - a killed or signalled commit
# leaves no step of its hook running, and a step stuck on a held build lock
# prints a status line each GATEHOUSE_LOCK_WAIT_S and is ended after six,
# with the holder named and never signalled
# (`bound-a-commit-hooks-build-lock-wait`).
# protects: gates/FR-1996 - a person's task commits as the person.
defmodule Gatehouse.GithooksPreCommitTest do
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture, only: [git!: 2, put!: 3]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @author ["-c", "user.name=t", "-c", "user.email=t@t"]
  @unformatted "defmodule A do\ndef a(  x ),do:   x\nend\n"

  # A Mix project whose hooks are the ones gatehouse ships, and a `mix`
  # first on the PATH that records each call before running the real one.
  defp fixture(root) do
    project = Path.join(root, "project")
    File.mkdir_p!(project)
    git!(project, ["init", "-q", "-b", "main"])
    :ok = Gatehouse.Githooks.install(project)

    put!(project, "mix.exs", """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.1.0"]
    end
    """)

    put!(project, ".formatter.exs", ~s([inputs: ["*.exs", "lib/**/*.ex"]]\n))
    put!(project, "README.md", "# Fixture\n")
    git!(project, ["add", "-A"])
    git!(project, @author ++ ["commit", "-q", "--no-verify", "-m", "Base"])

    bin = Path.join(root, "bin")
    calls = Path.join(root, "mix-calls")

    put!(
      bin,
      "mix",
      "#!/bin/sh\necho \"$*\" >> '#{calls}'\nexec '#{System.find_executable("mix")}' \"$@\"\n"
    )

    File.chmod!(Path.join(bin, "mix"), 0o755)

    %{project: project, bin: bin, calls: calls}
  end

  defp commit(%{project: project, bin: bin}) do
    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"GATEHOUSE_ACTOR", nil},
      {"MIX_DEPS_PATH", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil},
      {"MIX_ENV", nil}
    ]

    System.cmd("git", @author ++ ["commit", "-q", "-m", "Change the fixture"],
      cd: project,
      env: env,
      stderr_to_stdout: true
    )
  end

  defp mix_calls(%{calls: calls}) do
    case File.read(calls) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  @tag subject: "verification/FR-1101/S1"
  test "a fully staged unformatted file is formatted in the commit", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, "lib/a.ex", @unformatted)
    git!(fx.project, ["add", "lib/a.ex"])

    assert {_, 0} = commit(fx)

    committed = git!(fx.project, ["show", "HEAD:lib/a.ex"])

    assert committed ==
             Code.format_string!(@unformatted) |> IO.iodata_to_binary() |> Kernel.<>("\n")

    assert git!(fx.project, ["status", "--porcelain"]) == ""
    assert mix_calls(fx) == ["format --no-compile lib/a.ex"]
  end

  @tag subject: "gates/FR-1995/S1"
  test "a staged file with unstaged edits has its staged copy formatted", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, "lib/b.ex", @unformatted)
    git!(fx.project, ["add", "lib/b.ex"])
    edited = @unformatted <> "# more\n"
    put!(fx.project, "lib/b.ex", edited)

    assert {out, 0} = commit(fx)

    formatted = @unformatted |> Code.format_string!() |> IO.iodata_to_binary() |> Kernel.<>("\n")
    assert git!(fx.project, ["show", "HEAD:lib/b.ex"]) == formatted
    assert File.read!(Path.join(fx.project, "lib/b.ex")) == edited
    assert out =~ "formatted the staged copy of lib/b.ex"
  end

  # A formatter plugin makes `mix format` load paths, which compiles each
  # path dependency first; the plugin itself is defined in `.formatter.exs`,
  # so it loads without a build.
  defp with_plugin_and_path_dep(project, plugin_source) do
    put!(project, "mix.exs", """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.1.0", deps: [{:dep, path: "dep"}]]
    end
    """)

    put!(project, "dep/mix.exs", """
    defmodule Dep.MixProject do
      use Mix.Project
      def project, do: [app: :dep, version: "0.1.0"]
    end
    """)

    put!(project, "dep/lib/dep.ex", "defmodule Dep do\nend\n")

    put!(
      project,
      ".formatter.exs",
      plugin_source <> ~s([plugins: [Fixture.Plugin], inputs: ["*.exs", "lib/**/*.ex"]]\n)
    )

    git!(project, ["add", "-A"])
    git!(project, @author ++ ["commit", "-q", "--no-verify", "-m", "Plugin"])
  end

  @plugin """
  defmodule Fixture.Plugin do
    @behaviour Mix.Tasks.Format
    def features(_opts), do: [extensions: [".fx"]]
    def format(contents, _opts), do: contents
  end

  """

  test "with no dev build the hook formats a staged file and compiles nothing", %{tmp_dir: root} do
    fx = fixture(root)
    with_plugin_and_path_dep(fx.project, @plugin)
    put!(fx.project, "lib/a.ex", @unformatted)
    git!(fx.project, ["add", "lib/a.ex"])

    assert {out, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:lib/a.ex"]) ==
             Code.format_string!(@unformatted) |> IO.iodata_to_binary() |> Kernel.<>("\n")

    refute File.exists?(Path.join(fx.project, "_build")), "the hook compiled:\n#{out}"
    refute Enum.any?(mix_calls(fx), &(&1 =~ ~r/^compile\b/))
  end

  test "a file the hook cannot format without a compile is committed as it is and named",
       %{tmp_dir: root} do
    fx = fixture(root)
    with_plugin_and_path_dep(fx.project, "")
    put!(fx.project, "lib/a.ex", @unformatted)
    git!(fx.project, ["add", "lib/a.ex"])

    assert {out, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:lib/a.ex"]) == @unformatted
    assert out =~ "lib/a.ex"
    assert out =~ "Fixture.Plugin"
    refute File.exists?(Path.join(fx.project, "_build")), "the hook compiled:\n#{out}"
  end

  test "with no dev build the hook checks a partly staged file and compiles nothing",
       %{tmp_dir: root} do
    fx = fixture(root)
    with_plugin_and_path_dep(fx.project, @plugin)
    formatted = Code.format_string!(@unformatted) |> IO.iodata_to_binary() |> Kernel.<>("\n")
    put!(fx.project, "lib/b.ex", formatted)
    git!(fx.project, ["add", "lib/b.ex"])
    edited = formatted <> "# more\n"
    put!(fx.project, "lib/b.ex", edited)

    assert {out, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:lib/b.ex"]) == formatted
    assert File.read!(Path.join(fx.project, "lib/b.ex")) == edited
    refute File.exists?(Path.join(fx.project, "_build")), "the hook compiled:\n#{out}"
  end

  @tag subject: "verification/FR-1101/S3"
  test "with no Elixir file staged the commit starts no mix", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, "README.md", "# Fixture\n\nMore.\n")
    git!(fx.project, ["add", "README.md"])

    assert {_, 0} = commit(fx)

    assert git!(fx.project, ["rev-list", "--count", "HEAD"]) == "2\n"
    assert mix_calls(fx) == []
  end

  @contract "openspec/changes/c/contract/a_test.exs"
  @formatted Code.format_string!(@unformatted) |> IO.iodata_to_binary() |> Kernel.<>("\n")

  # The S2 fixture: the root formatter also names `priv/*/migrations`, whose
  # own `.formatter.exs` lists `*.exs`.
  defp with_migrations(project) do
    put!(
      project,
      ".formatter.exs",
      ~s([inputs: ["*.exs", "lib/**/*.ex"], subdirectories: ["priv/*/migrations"]]\n)
    )

    put!(project, "priv/repo/migrations/.formatter.exs", ~s([inputs: ["*.exs"]]\n))
    git!(project, ["add", "-A"])
    git!(project, @author ++ ["commit", "-q", "--no-verify", "-m", "Migrations"])
  end

  @tag subject: "verification/FR-1290/S1"
  test "a staged file outside the inputs is left unchanged", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, @contract, @unformatted)
    git!(fx.project, ["add", @contract])

    assert {out, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:" <> @contract]) == @unformatted
    refute out =~ @contract
    assert mix_calls(fx) == []
  end

  @tag subject: "verification/FR-1290/S2"
  test "an input file is still formatted", %{tmp_dir: root} do
    fx = fixture(root)
    with_migrations(fx.project)

    for path <- ["lib/a.ex", "priv/repo/migrations/1_a.exs", @contract] do
      put!(fx.project, path, @unformatted)
    end

    git!(fx.project, ["add", "-A"])

    assert {_, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:lib/a.ex"]) == @formatted
    assert git!(fx.project, ["show", "HEAD:priv/repo/migrations/1_a.exs"]) == @formatted
    assert git!(fx.project, ["show", "HEAD:" <> @contract]) == @unformatted
    assert mix_calls(fx) == ["format --no-compile lib/a.ex priv/repo/migrations/1_a.exs"]
  end

  @tag subject: "verification/FR-1290/S3"
  test "a merge commit keeps a merged file outside the inputs", %{tmp_dir: root} do
    fx = fixture(root)
    git!(fx.project, ["checkout", "-q", "-b", "side"])
    put!(fx.project, @contract, @unformatted)
    git!(fx.project, ["add", @contract])
    git!(fx.project, @author ++ ["commit", "-q", "--no-verify", "-m", "Side"])
    git!(fx.project, ["checkout", "-q", "main"])
    put!(fx.project, "README.md", "# Fixture\n\nMain.\n")
    git!(fx.project, ["add", "README.md"])
    git!(fx.project, @author ++ ["commit", "-q", "--no-verify", "-m", "Main"])
    git!(fx.project, @author ++ ["merge", "-q", "--no-ff", "--no-commit", "side"])

    assert {_, 0} = commit(fx)

    assert git!(fx.project, ["rev-list", "--parents", "-n", "1", "HEAD"])
           |> String.split()
           |> length() == 3

    assert git!(fx.project, ["show", "HEAD:" <> @contract]) ==
             git!(fx.project, ["show", "side:" <> @contract])
  end

  # A loop's merge of a moved base stages every file the base changed: formatting
  # them all outlived the turn, so the merge was never committed.
  @tag subject: "verification/FR-1290/S3"
  test "a merge commit formats what the merge wrote, not what the other side brought",
       %{tmp_dir: root} do
    fx = fixture(root)
    git!(fx.project, ["checkout", "-q", "-b", "side"])
    put!(fx.project, "lib/a.ex", "defmodule A do\nend\n")
    put!(fx.project, "lib/brought.ex", @unformatted)
    git!(fx.project, ["add", "lib"])
    git!(fx.project, @author ++ ["commit", "-q", "--no-verify", "-m", "Side"])
    git!(fx.project, ["checkout", "-q", "main"])
    put!(fx.project, "lib/a.ex", "defmodule B do\nend\n")
    git!(fx.project, ["add", "lib"])
    git!(fx.project, @author ++ ["commit", "-q", "--no-verify", "-m", "Main"])

    {_, 1} =
      System.cmd("git", @author ++ ["merge", "-q", "--no-ff", "side"],
        cd: fx.project,
        stderr_to_stdout: true
      )

    put!(fx.project, "lib/a.ex", @unformatted)
    git!(fx.project, ["add", "lib/a.ex"])

    assert {_, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:lib/a.ex"]) == @formatted
    assert git!(fx.project, ["show", "HEAD:lib/brought.ex"]) == @unformatted
    assert mix_calls(fx) == ["format --no-compile lib/a.ex"]
  end

  @tag subject: "verification/FR-1290/S4"
  test "a partly staged file outside the inputs is not refused", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, @contract, @unformatted)
    git!(fx.project, ["add", @contract])
    edited = @unformatted <> "# more\n"
    put!(fx.project, @contract, edited)

    assert {out, 0} = commit(fx)

    assert git!(fx.project, ["show", "HEAD:" <> @contract]) == @unformatted
    assert File.read!(Path.join(fx.project, @contract)) == edited
    refute out =~ "mix format"
  end

  # Design D5: a formatter file that cannot be evaluated refuses the commit
  # as a failed `mix format` does, rather than formatting every staged file.
  test "a formatter file that cannot be read refuses the commit", %{tmp_dir: root} do
    fx = fixture(root)
    put!(fx.project, ".formatter.exs", ~s(raise "broken formatter"\n))
    git!(fx.project, ["add", "-A"])
    git!(fx.project, @author ++ ["commit", "-q", "--no-verify", "-m", "Broken"])
    put!(fx.project, "lib/a.ex", @unformatted)
    git!(fx.project, ["add", "lib/a.ex"])

    assert {out, 1} = commit(fx)

    assert out =~ "broken formatter"
    assert out =~ "fix:"
    assert git!(fx.project, ["show", ":lib/a.ex"]) == @unformatted
    assert mix_calls(fx) == []
  end

  # Design D1: the helper's members are the files `mix format` with no file
  # argument changes when every Elixir file of the tree is unformatted.
  @tag subject: "verification/FR-1290/S2"
  test "the helper's members are what mix format with no argument formats",
       %{tmp_dir: root} do
    dir = Path.join(root, "cross")

    unformatted = %{
      "mix.exs" =>
        "defmodule Cross.MixProject do\nuse Mix.Project\ndef project, do: [app: :cross,   version: \"0.1.0\"]\nend\n",
      ".formatter.exs" =>
        ~s([inputs:   ["*.exs", "lib/**/*.ex"], subdirectories: ["priv/*/migrations"]]\n),
      "priv/repo/migrations/.formatter.exs" => ~s([inputs:   ["*.exs"]]\n),
      "lib/a.ex" => @unformatted,
      "lib/nested/c.ex" => @unformatted,
      "lib/.hidden/b.ex" => @unformatted,
      "priv/repo/migrations/1_a.exs" => @unformatted,
      "priv/repo/seeds.exs" => @unformatted,
      "test/x_test.exs" => @unformatted,
      @contract => @unformatted
    }

    for {path, text} <- unformatted, do: put!(dir, path, text)

    list = Path.join(root, "paths")
    File.write!(list, Enum.map_join(Map.keys(unformatted), &(&1 <> "\n")))

    {members, 0} =
      System.cmd("sh", ["-c", ~s(elixir "$0" < "$1"), helper(), list], cd: dir)

    {_, 0} =
      System.cmd("mix", ["format"],
        cd: dir,
        env: [{"MIX_DEPS_PATH", nil}, {"MIX_BUILD_PATH", nil}, {"MIX_ENV", nil}],
        stderr_to_stdout: true
      )

    changed =
      for {path, text} <- unformatted,
          File.read!(Path.join(dir, path)) != text,
          do: path

    assert Enum.sort(String.split(members, "\n", trim: true)) == Enum.sort(changed)
    assert "lib/.hidden/b.ex" in changed
    refute @contract in changed
  end

  @tag subject: "testing/FR-1344/S1"
  test "an actor commit runs its gate in the preferred env, not the caller MIX_ENV",
       %{tmp_dir: root} do
    fx = fixture(root)
    git!(fx.project, ["switch", "-q", "-c", "lane/env"])
    put!(fx.project, ".gatehouse.exs", "[]\n")
    git!(fx.project, ["add", ".gatehouse.exs"])

    put!(
      fx.bin,
      "mix",
      """
      #!/bin/sh
      echo "env=${MIX_ENV:-unset} $*" >> '#{fx.calls}'
      if [ "$1" = gatehouse.run ]; then
        dir="$(git rev-parse --path-format=absolute --git-common-dir)/gatehouse"
        mkdir -p "$dir"
        printf '{"gate":"precommit","tree":"%s","status":"ok"}\\n' "$4" >> "$dir/verdicts.jsonl"
      fi
      """
    )

    env = [
      {"PATH", fx.bin <> ":" <> System.get_env("PATH")},
      {"GATEHOUSE_ACTOR", "orchestrator"},
      {"GATEHOUSE_IN_HOOK", nil},
      {"MIX_ENV", "dev"}
    ]

    assert {_, 0} =
             System.cmd("git", @author ++ ["commit", "-q", "-m", "Add the gate settings"],
               cd: fx.project,
               env: env,
               stderr_to_stdout: true
             )

    assert "env=unset gatehouse.run precommit --tree " <> _ =
             Enum.find(mix_calls(fx), &(&1 =~ "gatehouse.run"))
  end

  # testing/FR-2141, testing/FR-2142: a lane checkout whose one guard run
  # (`readonly,test_integrity`) runs `step` (sh), and whose every
  # other `mix` call is the real one. The holders and the waiting step take
  # the fixture's real Mix build lock; nothing waits longer than the bound
  # each test sets.
  @real_mix System.find_executable("mix")

  defp lane_fixture(root, step) do
    fx = fixture(root)
    put!(fx.project, ".gatehouse.exs", "[]\n")
    git!(fx.project, ["add", ".gatehouse.exs"])
    git!(fx.project, @author ++ ["commit", "-q", "--no-verify", "-m", "Gates"])
    git!(fx.project, ["switch", "-q", "-c", "lane/x"])

    put!(fx.bin, "mix", """
    #!/bin/sh
    if [ "$1 $2" = "gatehouse.step readonly,test_integrity" ]; then
    #{step}
    exit 0
    fi
    [ "$1" = gatehouse.step ] && exit 0
    exec '#{@real_mix}' "$@"
    """)

    put!(fx.project, "README.md", "# Fixture\n\nLane.\n")
    git!(fx.project, ["add", "README.md"])

    fx = Map.merge(fx, %{root: root, pids: Path.join(root, "pids")})
    on_exit(fn -> for pid <- pids(fx), do: System.cmd("kill", ["-KILL", pid]) end)
    fx
  end

  defp mix_env do
    [
      {"MIX_ENV", nil},
      {"MIX_DEPS_PATH", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil}
    ]
  end

  # `git commit` in its own task; its pid lands in `root/git-pid`. Git
  # reports any hook failure as 1, so the scenarios that read the hook's own
  # exit run it through a wrapper that writes it to `root/hook-status`.
  defp start_commit(fx, env, hook_status? \\ false) do
    env =
      [
        {"PATH", fx.bin <> ":" <> System.get_env("PATH")},
        {"GATEHOUSE_ACTOR", "agent"},
        {"GATEHOUSE_IN_HOOK", nil}
      ] ++ mix_env() ++ env

    hooks = if hook_status?, do: ~s( -c core.hooksPath="#{wrapped_hooks(fx)}"), else: ""

    script =
      ~s(echo $$ > "$0"; exec git -c user.name=t -c user.email=t@t#{hooks} commit -q -m Lane)

    gitpid = Path.join(fx.root, "git-pid")

    Task.async(fn ->
      System.cmd("sh", ["-c", script, gitpid], cd: fx.project, env: env, stderr_to_stdout: true)
    end)
  end

  defp wrapped_hooks(fx) do
    dir = Path.join(fx.root, "wrapped-hooks")
    status = Path.join(fx.root, "hook-status")
    hook = Path.join(Gatehouse.Githooks.dir(), "pre-commit")
    put!(dir, "pre-commit", ~s(#!/bin/sh\n'#{hook}' "$@"; s=$?; echo $s > '#{status}'; exit $s\n))
    File.chmod!(Path.join(dir, "pre-commit"), 0o755)
    dir
  end

  defp hook_status(fx), do: fx.root |> Path.join("hook-status") |> File.read!() |> String.trim()

  # The `-e` code of a `mix run` that takes the build lock, writes its OS
  # pid to `marker`, and holds the lock until `release` exists (never, when
  # `nil`).
  defp hold_code(marker, release) do
    until = if release, do: ~s|File.exists?("#{release}")|, else: "false"

    ~s|Mix.Project.with_build_lock(fn -> File.write!("#{marker}", System.pid()); | <>
      ~s|w = fn w -> if #{until}, do: :ok, else: (Process.sleep(100); w.(w)) end; w.(w) end)|
  end

  defp mix_run(code), do: "'#{@real_mix}' run --no-compile --no-start -e '#{code}'"

  # A holder whose parent shell has exited: a leftover.
  defp leftover_holder(fx, release \\ nil) do
    marker = Path.join(fx.root, "holder")
    log = Path.join(fx.root, "holder.log")
    cmd = "#{mix_run(hold_code(marker, release))} > '#{log}' 2>&1 < /dev/null &"
    {_, 0} = System.cmd("sh", ["-c", cmd], cd: fx.project, env: mix_env())
    holder = await_file(marker)
    File.write!(fx.pids, holder <> "\n", [:append])
    holder
  end

  # A holder whose parent shell waits for it: a live run.
  defp live_holder(fx) do
    marker = Path.join(fx.root, "holder")
    log = Path.join(fx.root, "holder.log")
    cmd = "#{mix_run(hold_code(marker, nil))} > '#{log}' 2>&1 < /dev/null & wait"

    port =
      Port.open({:spawn_executable, "/bin/sh"}, [
        :binary,
        args: ["-c", cmd],
        cd: fx.project,
        env: for({k, v} <- mix_env(), do: {to_charlist(k), (v && to_charlist(v)) || false})
      ])

    {:os_pid, parent} = Port.info(port, :os_pid)
    holder = await_file(marker)
    File.write!(fx.pids, holder <> "\n", [:append])
    {holder, Integer.to_string(parent)}
  end

  defp await_file(path, ms \\ 120_000) do
    deadline = System.monotonic_time(:millisecond) + ms

    Stream.repeatedly(fn ->
      case File.read(path) do
        {:ok, text} when text != "" -> String.trim(text)
        _ -> Process.sleep(100) && nil
      end
    end)
    |> Enum.find(fn found ->
      found != nil or
        (System.monotonic_time(:millisecond) > deadline and flunk("no #{path}"))
    end)
  end

  defp pids(fx) do
    case File.read(fx.pids) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  defp alive?(pid) do
    {stat, _} = System.cmd("ps", ["-o", "stat=", "-p", pid])
    stat = String.trim(stat)
    stat != "" and not String.starts_with?(stat, "Z")
  end

  defp all_gone_within?(pids, ms) do
    deadline = System.monotonic_time(:millisecond) + ms

    Stream.repeatedly(fn -> Enum.filter(pids, &alive?/1) end)
    |> Enum.find(fn alive ->
      alive == [] or System.monotonic_time(:millisecond) > deadline or
        (Process.sleep(200) && false)
    end)
    |> Kernel.==([])
  end

  defp commits(fx), do: git!(fx.project, ["rev-list", "--count", "HEAD"]) |> String.trim()

  # The readonly guard records its pid and its hook's, then runs a nested
  # `mix` that holds the build lock until signalled.
  defp blocking_step(root) do
    nested = Path.join(root, "nested")

    """
    echo $$ >> '#{Path.join(root, "pids")}'
    echo $PPID > '#{Path.join(root, "hook-pid")}'
    #{mix_run(hold_code(nested, nil))}
    """
  end

  defp lock_free?(fx) do
    {out, status} =
      System.cmd("sh", ["-c", mix_run("Mix.Project.with_build_lock(fn -> :ok end)")],
        cd: fx.project,
        env: mix_env(),
        stderr_to_stdout: true
      )

    status == 0 and not (out =~ "Waiting for lock")
  end

  @tag subject: "testing/FR-2141/S1"
  test "a killed commit leaves no step of its hook running", %{tmp_dir: root} do
    fx = lane_fixture(root, blocking_step(root))
    task = start_commit(fx, [])
    nested = await_file(Path.join(root, "nested"))
    File.write!(fx.pids, nested <> "\n", [:append])

    System.cmd("kill", ["-KILL", await_file(Path.join(root, "git-pid"))])

    assert all_gone_within?(pids(fx), 10_000),
           "the hook's step outlived its killed commit: #{inspect(Enum.filter(pids(fx), &alive?/1))}"

    assert {_, status} = Task.await(task, 10_000)
    assert status != 0
    assert lock_free?(fx)
    assert commits(fx) == "2"
  end

  @tag subject: "testing/FR-2141/S2"
  test "a terminated hook ends its step", %{tmp_dir: root} do
    fx = lane_fixture(root, blocking_step(root))
    task = start_commit(fx, [])
    nested = await_file(Path.join(root, "nested"))
    File.write!(fx.pids, nested <> "\n", [:append])

    System.cmd("kill", ["-TERM", await_file(Path.join(root, "hook-pid"))])

    assert {:ok, {_, status}} = Task.yield(task, 10_000)
    assert status != 0

    assert all_gone_within?(pids(fx), 10_000),
           "the hook's step outlived the hook: #{inspect(Enum.filter(pids(fx), &alive?/1))}"

    assert commits(fx) == "2"
  end

  # The readonly guard takes the build lock once and passes; before that it
  # is silent for `quiet` seconds, as a slow compile is.
  defp waiting_step(quiet) do
    sleep = if quiet > 0, do: "sleep #{quiet}\n", else: ""
    sleep <> mix_run("Mix.Project.with_build_lock(fn -> :ok end)")
  end

  defp real_dir(dir) do
    {out, 0} = System.cmd("pwd", ["-P"], cd: dir)
    String.trim(out)
  end

  @tag subject: ["testing/FR-2142/S1", "gates/FR-1997/S1"]
  test "a leftover holder is named and the commit is refused", %{tmp_dir: root} do
    fx = lane_fixture(root, waiting_step(0))
    holder = leftover_holder(fx)

    task = start_commit(fx, [{"GATEHOUSE_LOCK_WAIT_S", "1"}], true)

    assert {:ok, {out, 1}} = Task.yield(task, 20_000)
    assert hook_status(fx) == "75"
    assert out =~ "waiting 1 s so far on the build lock held by process #{holder}"
    assert out =~ "waited 6 s on the build lock"
    assert out =~ "held by process #{holder}"
    assert out =~ "holder #{holder}: "
    assert out =~ "with_build_lock"
    assert out =~ ~r/age [0-9:-]+, cwd #{Regex.escape(real_dir(fx.project))}/
    assert out =~ "is gone, so it is a leftover"
    assert out =~ "fix: kill #{holder}\n"
    assert alive?(holder)
    assert commits(fx) == "2"
  end

  @tag subject: "testing/FR-2142/S2"
  test "a live holder is named without a kill", %{tmp_dir: root} do
    fx = lane_fixture(root, waiting_step(0))
    {holder, parent} = live_holder(fx)

    task = start_commit(fx, [{"GATEHOUSE_LOCK_WAIT_S", "1"}], true)

    assert {:ok, {out, 1}} = Task.yield(task, 20_000)
    assert hook_status(fx) == "75"
    assert out =~ "holder #{holder}: "
    assert out =~ "its parent #{parent} "
    assert out =~ "is alive"

    fixes = out |> String.split("\n") |> Enum.filter(&String.starts_with?(&1, "fix:"))
    assert fixes != []
    refute Enum.any?(fixes, &(&1 =~ "kill"))

    assert out |> String.trim_trailing() |> String.split("\n") |> List.last() ==
             Gatehouse.Refusal.fix("pre_commit.build_lock")

    assert alive?(holder)
    assert commits(fx) == "2"
  end

  @tag subject: "testing/FR-2142/S3"
  test "a lock freed within the bound lets the commit on", %{tmp_dir: root} do
    # Silent for 6 s before it waits, past the bound: only the lock line
    # starts the bound.
    fx = lane_fixture(root, waiting_step(6))
    release = Path.join(root, "release")
    leftover_holder(fx, release)

    task = start_commit(fx, [{"GATEHOUSE_LOCK_WAIT_S", "5"}])

    step_out = Path.join(fx.project, ".git/gatehouse-commit.log.step")
    deadline = System.monotonic_time(:millisecond) + 120_000

    Stream.repeatedly(fn -> File.read(step_out) end)
    |> Enum.find(fn read ->
      (match?({:ok, text} when is_binary(text), read) and elem(read, 1) =~ "Waiting for lock") or
        System.monotonic_time(:millisecond) > deadline or (Process.sleep(100) && false)
    end)

    Process.sleep(2_000)
    File.write!(release, "")

    assert {out, 0} = Task.await(task, 60_000)
    refute out =~ "refused"
    assert commits(fx) == "3"
  end

  @tag subject: "gates/FR-1996/S1"
  test "a person task in an agent session runs the guards as the orchestrator",
       %{tmp_dir: root} do
    seen = Path.join(root, "guard-actor")
    fx = lane_fixture(root, "echo \"$GATEHOUSE_ACTOR\" > '#{seen}'")

    assert {_, 0} = fx |> start_commit([{"GATEHOUSE_PERSON_TASK", "1"}]) |> Task.await(60_000)
    assert File.read!(seen) == "orchestrator\n"
  end

  defp helper, do: Path.join(Gatehouse.Githooks.dir(), "format-inputs.exs")
end
