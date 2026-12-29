defmodule Gatehouse.OpenSpec.ClaudePluginSessionStartTest do
  @moduledoc """
  The plugin's `SessionStart` hook prepares the checkout it opens in once per
  `mix.lock`, in the gates' env, without holding the session
  (`testing/FR-1003`). The `mix` stub logs each command's checkout, env and
  arguments; `STUB_HOLD` holds the step `STUB_HOLD_STEP` names (`mix compile`) until a line arrives.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1003, testing/FR-1307, testing/FR-1507, testing/FR-9333

  @package Path.expand("..", __DIR__)
  @plugin Path.join(@package, "priv/claude_plugin")
  @script Path.join(@plugin, "scripts/session-start.sh")
  @steps "deps.get,compile,gatehouse.githooks"

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub = Path.join(bin, "mix")

    File.write!(stub, """
    #!/usr/bin/env bash
    printf '%s %s %s\\n' "$(basename "$PWD")" "${MIX_ENV:-none}" "$*" >> "#{dir}/mix.log"
    ps -o pgid= -p $$ >> "#{dir}/pgids"
    echo "$1 ${LAGRANGE_MIX_MAX_WAIT_S:-none}" >> "#{dir}/waits"
    if [ "$1" = "${STUB_HOLD_STEP:-compile}" ] && [ -n "${STUB_HOLD:-}" ]; then
      # Opened read-write and bounded, so a hook that waits on the step ends.
      exec 3<>"$STUB_HOLD"
      read -t 30 -r _ <&3
    fi
    if [ "$1" = deps.get ]; then
      [ "${STUB_FAIL:-}" = deps.get ] && { echo 'could not reach hex.pm'; exit 1; }
      mkdir -p deps/dep_a
    fi
    if [ "$1" = compile ]; then mkdir -p _build && touch _build/stub_compiled; fi
    exit 0
    """)

    File.chmod!(stub, 0o755)

    main = Path.join(dir, "main")
    File.mkdir_p!(main)
    File.write!(Path.join(main, ".gatehouse.exs"), "[]\n")
    File.write!(Path.join(main, "mix.exs"), "")
    File.write!(Path.join(main, "mix.lock"), "%{}\n")
    File.write!(Path.join(main, ".gitignore"), "deps/\n_build/\n")
    git(main, ["init", "-b", "main", "-q"])
    git(main, ["add", "-A"])
    git(main, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "init"])

    worktree = Path.join(dir, "wt")
    git(main, ["worktree", "add", "-q", worktree])

    {:ok, bin: bin, main: main, worktree: worktree, log: Path.join(dir, "mix.log")}
  end

  defp session(ctx, cwd, env \\ []) do
    input = Path.join(ctx.tmp_dir, "input.json")
    File.write!(input, JSON.encode!(%{hook_event_name: "SessionStart", cwd: cwd}))

    System.shell(~s(ps -o pgid= -p $$ > "#{ctx.tmp_dir}/hook_pgid"; exec #{@script} < #{input}),
      env:
        [
          {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
          {"CLAUDE_PROJECT_DIR", ctx.main},
          {"MIX_ENV", nil},
          {"MIX_DEPS_PATH", nil},
          {"MIX_BUILD_PATH", nil}
        ] ++ env
    )
  end

  defp lock_hash(checkout) do
    :crypto.hash(:sha256, File.read!(Path.join(checkout, "mix.lock")))
    |> Base.encode16(case: :lower)
  end

  defp stamp!(checkout, text) do
    File.mkdir_p!(Path.join(checkout, "_build"))
    File.write!(Path.join(checkout, "_build/gatehouse_prepared"), text)
  end

  defp fifo!(path) do
    {_, 0} = System.cmd("mkfifo", [path])
    path
  end

  # A pipe drops what it holds once its last open end closes, so a line sent
  # before the stub opens the pipe would be lost and the stub would wait out
  # its bound. The test holds the pipe open until it ends; `Port.command/2`
  # sends a line through it, and the port's close ends `cat`. `cat` is not
  # exec'd: bash keeps its stdout to the port, whose EOF would close the port.
  defp hold_open!(fifo) do
    bash = System.find_executable("bash")

    Port.open({:spawn_executable, bash}, [
      :binary,
      args: ["-c", ~s(exec 3<>"$0"; cat >&3), fifo]
    ])
  end

  # A pipe opened read-write never blocks its opener, so the read cannot hang the test.
  defp receive_line(fifo),
    do: System.cmd("bash", ["-c", ~s(exec 3<>"$0"; read -t 30 -r line <&3 && echo "$line"), fifo])

  # A port's child leads its own process group and the hook's background step
  # stays in it, so ending the groups the stub saw ends whatever the hook left
  # running, however the test ended. `Gatehouse.Signal` never ends a group
  # below 2 or the BEAM's own.
  defp end_groups(dir) do
    case File.read(Path.join(dir, "pgids")) do
      {:ok, text} ->
        for group <- Enum.uniq(String.split(text)), do: Gatehouse.Signal.group(group, "TERM")

      {:error, _} ->
        []
    end
  end

  defp context(""), do: nil
  defp context(out), do: JSON.decode!(out)["hookSpecificOutput"]["additionalContext"]

  defp git(dir, args) do
    {out, status} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    assert status == 0, out
    out
  end

  @tag scenario: "testing/FR-1003/S1"
  test "testing/FR-1003/S1 a fresh linked worktree is prepared, not the main checkout", ctx do
    assert {_, 0} = session(ctx, Path.join(ctx.worktree, "lib"))

    assert File.dir?(Path.join(ctx.worktree, "deps/dep_a"))

    assert File.read!(ctx.log) ==
             "wt test deps.get\nwt test compile\nwt test gatehouse.githooks\n"

    refute File.exists?(Path.join(ctx.main, "deps"))
    assert git(ctx.main, ["status", "--porcelain"]) == ""
  end

  @tag subject: "testing/FR-1003/linked-deps"
  test "a worktree whose deps links to a shared directory is prepared in a clone of its own",
       ctx do
    shared = Path.join(ctx.tmp_dir, "shared")
    File.mkdir_p!(Path.join(shared, "dep_old"))
    File.ln_s!(shared, Path.join(ctx.worktree, "deps"))
    stamp!(ctx.worktree, lock_hash(ctx.worktree) <> " test #{@steps}\n")

    assert {_, 0} = session(ctx, ctx.worktree)

    deps = Path.join(ctx.worktree, "deps")
    assert {:ok, %File.Stat{type: :directory}} = File.lstat(deps)
    assert File.ls!(deps) |> Enum.sort() == ["dep_a", "dep_old"]
    assert File.ls!(shared) == ["dep_old"]
  end

  @tag scenario: "testing/FR-1003/S2"
  test "testing/FR-1003/S2 a failed deps.get starts the session and names it", ctx do
    File.mkdir_p!(Path.join(ctx.worktree, "deps/dep_a"))
    assert {out, 0} = session(ctx, ctx.worktree, [{"STUB_FAIL", "deps.get"}])

    text = context(out)
    assert text =~ ctx.worktree
    assert text =~ "mix deps.get"
    assert text =~ "could not reach hex.pm"
    assert File.read!(ctx.log) == "wt test deps.get\n"

    assert {_, 0} = session(ctx, ctx.worktree)

    assert File.read!(ctx.log) ==
             "wt test deps.get\n" <>
               "wt test deps.get\nwt test compile\nwt test gatehouse.githooks\n"
  end

  @tag subject: "testing/FR-1003"
  test "the session entry is declared with a five-minute timeout" do
    hooks = JSON.decode!(File.read!(Path.join(@plugin, "hooks/hooks.json")))["hooks"]

    assert [%{"hooks" => [entry]}] = hooks["SessionStart"]
    assert entry["command"] == "${CLAUDE_PLUGIN_ROOT}/priv/claude_plugin/scripts/session-start.sh"
    assert entry["timeout"] == 300
  end

  @tag scenario: "testing/FR-1003/S4"
  test "testing/FR-1003/S4 a slow preparation ends the hook within the wait and finishes behind it",
       ctx do
    on_exit(fn -> end_groups(ctx.tmp_dir) end)
    hold = fifo!(Path.join(ctx.tmp_dir, "hold"))
    holder = hold_open!(hold)

    # `mix compile` is held and the wait outlasts the stubbed `mix deps.get`, so the wait ends inside the compile.
    env = [{"GATEHOUSE_PREPARE_WAIT", "10"}, {"STUB_HOLD", hold}]

    assert {out, 0} = session(ctx, ctx.worktree, env)

    text = context(out)
    assert text =~ ctx.worktree
    assert text =~ "mix compile"
    assert text =~ Path.join(ctx.worktree, "_build/gatehouse_prepare.log")
    refute File.exists?(Path.join(ctx.worktree, "_build/gatehouse_prepared"))

    # The stamp is a pipe, so the read below waits for the background step's write.
    stamp = fifo!(Path.join(ctx.worktree, "_build/gatehouse_prepared"))
    Port.command(holder, "go\n")
    assert receive_line(stamp) == {lock_hash(ctx.worktree) <> " test #{@steps}\n", 0}
    assert File.read!(ctx.log) =~ "wt test gatehouse.githooks\n"
  end

  @tag scenario: "deployment/FR-12264/S2"
  test "the steps started from an agent shell wait for a seat by a bound of their own", ctx do
    agent = {"CLAUDECODE", "1"}
    assert {"", 0} = session(ctx, ctx.worktree, [agent, {"LAGRANGE_MIX_MAX_WAIT_S", nil}])

    assert File.read!(Path.join(ctx.tmp_dir, "waits")) ==
             "deps.get 7200\ncompile 7200\ngatehouse.githooks 7200\n"

    File.rm!(Path.join(ctx.tmp_dir, "waits"))
    File.rm!(Path.join(ctx.worktree, "_build/gatehouse_prepared"))
    assert {"", 0} = session(ctx, ctx.worktree, [agent, {"LAGRANGE_MIX_MAX_WAIT_S", "60"}])
    assert File.read!(Path.join(ctx.tmp_dir, "waits")) =~ "compile 60\n"
  end

  @tag scenario: "testing/FR-1003/S5"
  test "testing/FR-1003/S5 a prepared checkout runs only gatehouse.githooks", ctx do
    File.mkdir_p!(Path.join(ctx.worktree, "deps"))
    stamp!(ctx.worktree, lock_hash(ctx.worktree) <> " test #{@steps}\n")

    assert {"", 0} = session(ctx, ctx.worktree)
    assert File.read!(ctx.log) == "wt test gatehouse.githooks\n"
  end

  @tag subject: "verification/FR-1139/export"
  test "a checkout with person-gated commands exports them, prepared or not", ctx do
    File.write!(Path.join(ctx.worktree, ".gatehouse.exs"), "[openspec: [person_gated: []]]\n")

    assert {_, 0} = session(ctx, ctx.worktree)
    assert String.ends_with?(File.read!(ctx.log), "gatehouse.openspec.gate_export\n")
    File.rm!(ctx.log)

    assert {_, 0} = session(ctx, ctx.worktree)

    assert File.read!(ctx.log) =~
             ~r/\Awt \w+ gatehouse\.githooks\nwt \w+ gatehouse\.openspec\.gate_export\n\z/

    shim = Path.join(ctx.bin, "lagrange-mix")
    File.rename!(Path.join(ctx.bin, "mix"), shim)
    File.ln_s!(shim, Path.join(ctx.bin, "mix"))
    File.mkdir_p!(Path.join(ctx.worktree, "deps/gatehouse/priv/githooks"))
    File.rm!(ctx.log)

    assert {_, 0} = session(ctx, ctx.worktree)
    assert File.read!(ctx.log) =~ ~r/\Awt \w+ gatehouse\.openspec\.gate_export\n\z/
  end

  @tag subject: "coding-loop/FR-2128/hook"
  test "coding-loop/FR-2128 a prepared checkout whose mix is lagrange-mix sets its hooks without a run",
       ctx do
    shim = Path.join(ctx.bin, "lagrange-mix")
    File.rename!(Path.join(ctx.bin, "mix"), shim)
    File.ln_s!(shim, Path.join(ctx.bin, "mix"))
    hooks = "deps/gatehouse/priv/githooks"
    File.mkdir_p!(Path.join(ctx.worktree, hooks))
    stamp!(ctx.worktree, lock_hash(ctx.worktree) <> " test #{@steps}\n")

    assert {"", 0} = session(ctx, ctx.worktree)
    refute File.exists?(ctx.log)
    assert String.trim(git(ctx.worktree, ["config", "core.hooksPath"])) == hooks

    own = Path.join(ctx.tmp_dir, "own_hooks")
    File.mkdir_p!(own)
    git(ctx.worktree, ["config", "core.hooksPath", own])
    assert {"", 0} = session(ctx, ctx.worktree)
    refute File.exists?(ctx.log)
    assert String.trim(git(ctx.worktree, ["config", "core.hooksPath"])) == own

    File.rm!(Path.join(ctx.worktree, "_build/gatehouse_prepared"))
    assert {"", 0} = session(ctx, ctx.worktree)
    assert File.read!(ctx.log) == "wt test deps.get\nwt test compile\n"

    assert File.read!(Path.join(ctx.worktree, "_build/gatehouse_prepared")) ==
             lock_hash(ctx.worktree) <> " test #{@steps}\n"
  end

  @tag scenario: "testing/FR-1003/S6"
  test "testing/FR-1003/S6 a changed lock prepares again and stamps the new lock", ctx do
    File.mkdir_p!(Path.join(ctx.worktree, "deps"))
    stamp!(ctx.worktree, lock_hash(ctx.worktree) <> " test #{@steps}\n")
    File.write!(Path.join(ctx.worktree, "mix.lock"), ~s(%{"oban": {:hex, :oban, "2.20.1"}}\n))

    assert {"", 0} = session(ctx, ctx.worktree)

    assert File.read!(ctx.log) ==
             "wt test deps.get\nwt test compile\nwt test gatehouse.githooks\n"

    assert File.read!(Path.join(ctx.worktree, "_build/gatehouse_prepared")) ==
             lock_hash(ctx.worktree) <> " test #{@steps}\n"
  end

  @tag scenario: "testing/FR-1003/S7"
  test "testing/FR-1003/S7 the hook compiles in the env the gates use and in no other", ctx do
    assert {_, 0} = session(ctx, ctx.worktree)

    envs =
      for line <- String.split(File.read!(ctx.log), "\n", trim: true),
          do: Enum.at(String.split(line), 1)

    assert "wt test compile" in String.split(File.read!(ctx.log), "\n")
    assert Enum.uniq(envs) == ["test"]
  end

  @tag scenario: "testing/FR-1307/S1"
  test "testing/FR-1307/S1 a linked _build is copied, its target untouched", ctx do
    shared = Path.join(ctx.main, "_build")
    File.mkdir_p!(shared)
    File.write!(Path.join(shared, "marker"), "main")
    link = Path.join(ctx.worktree, "_build")
    File.ln_s!(shared, link)

    assert {out, 0} = session(ctx, ctx.worktree)

    assert {:ok, %File.Stat{type: :directory}} = File.lstat(link)
    assert File.read!(Path.join(link, "marker")) == "main"
    assert File.exists?(Path.join(link, "stub_compiled"))
    assert File.read!(Path.join(shared, "marker")) == "main"
    refute File.exists?(Path.join(shared, "stub_compiled"))
    assert context(out) =~ "#{link} linked to #{shared}"
  end

  @tag scenario: "testing/FR-1307/S2"
  test "testing/FR-1307/S2 a dangling link starts empty", ctx do
    missing = Path.join(ctx.tmp_dir, "gone/_build")
    link = Path.join(ctx.worktree, "_build")
    File.ln_s!(missing, link)

    assert {out, 0} = session(ctx, ctx.worktree)

    assert {:ok, %File.Stat{type: :directory}} = File.lstat(link)
    refute File.exists?(missing)
    assert File.read!(ctx.log) =~ "wt test compile\n"
    assert context(out) =~ "#{link} linked to #{missing}"
  end

  @tag scenario: "testing/FR-9333/S1"
  test "testing/FR-9333/S1 a build root copied from _build/test gets its priv links back", ctx do
    File.mkdir_p!(Path.join(ctx.worktree, "deps/app/priv"))
    File.write!(Path.join(ctx.worktree, "deps/app/priv/seed.csv"), "rows")
    File.mkdir_p!(Path.join(ctx.worktree, "_build/test/lib/app"))
    File.ln_s!("../../../../deps/app/priv", Path.join(ctx.worktree, "_build/test/lib/app/priv"))
    root = Path.join(ctx.worktree, "_build/as-pool")
    File.mkdir_p!(root)
    {_, 0} = System.cmd("cp", ["-a", Path.join(ctx.worktree, "_build/test"), root])
    refute File.exists?(Path.join(root, "test/lib/app/priv/seed.csv"))

    assert {_out, 0} = session(ctx, ctx.worktree, [{"MIX_BUILD_ROOT", root}])

    assert File.read!(Path.join(root, "test/lib/app/priv/seed.csv")) == "rows"
  end

  @tag scenario: "testing/FR-1507/S1"
  test "testing/FR-1507/S1 a bare worktree is seeded from the main checkout", ctx do
    main = ctx.main
    File.mkdir_p!(Path.join(main, "deps/dep_main"))
    File.mkdir_p!(Path.join(main, "_build/test/lib/dep_main/.mix"))
    File.write!(Path.join(main, "_build/test/lib/dep_main/.mix/compile.erlang"), "main sources")
    File.write!(Path.join(main, "_build/gatehouse_prepared"), "main stamp")
    File.mkdir_p!(Path.join(main, "assets/node_modules/pkg"))
    File.write!(Path.join(main, "assets/package.json"), "{}")
    git(main, ["add", "assets/package.json"])
    git(main, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "assets"])
    git(ctx.worktree, ["merge", "-q", "--ff-only", "main"])

    assert {out, 0} = session(ctx, ctx.worktree)

    wt = ctx.worktree
    assert File.dir?(Path.join(wt, "deps/dep_main"))
    assert File.dir?(Path.join(wt, "assets/node_modules/pkg"))
    assert File.dir?(Path.join(wt, "_build/test/lib/dep_main"))
    refute File.exists?(Path.join(wt, "_build/test/lib/dep_main/.mix/compile.erlang"))
    refute File.read!(Path.join(wt, "_build/gatehouse_prepared")) =~ "main stamp"
    assert File.read!(Path.join(main, "_build/gatehouse_prepared")) == "main stamp"
    assert File.exists?(Path.join(main, "_build/test/lib/dep_main/.mix/compile.erlang"))
    refute File.exists?(Path.join(main, "_build/stub_compiled"))

    for seed <- ["_build", "deps", "assets/node_modules"],
        do: assert(context(out) =~ "#{wt}/#{seed} was missing", out)
  end

  @tag scenario: "testing/FR-1507/S2"
  test "testing/FR-1507/S2 a directory the worktree holds is kept", ctx do
    File.mkdir_p!(Path.join(ctx.main, "deps/dep_main"))
    File.mkdir_p!(Path.join(ctx.worktree, "deps/dep_own"))

    assert {out, 0} = session(ctx, ctx.worktree)

    assert File.ls!(Path.join(ctx.worktree, "deps")) |> Enum.sort() == ["dep_a", "dep_own"]
    refute (context(out) || "") =~ "deps was missing"
  end

  @tag scenario: "testing/FR-1067/S1"
  test "testing/FR-1067/S1 the steps outlive a hang-up and a termination of the hook group",
       ctx do
    on_exit(fn -> end_groups(ctx.tmp_dir) end)
    hold = fifo!(Path.join(ctx.tmp_dir, "hold"))
    holder = hold_open!(hold)
    env = [{"GATEHOUSE_PREPARE_WAIT", "5"}, {"STUB_HOLD", hold}]

    assert {out, 0} = session(ctx, ctx.worktree, env)
    assert context(out) =~ "mix compile"

    hook_group = File.read!(Path.join(ctx.tmp_dir, "hook_pgid"))
    for signal <- ["HUP", "TERM"], do: Gatehouse.Signal.group(hook_group, signal)

    stamp = fifo!(Path.join(ctx.worktree, "_build/gatehouse_prepared"))
    Port.command(holder, "go\n")
    assert receive_line(stamp) == {lock_hash(ctx.worktree) <> " test #{@steps}\n", 0}
    assert File.read!(ctx.log) =~ "wt test gatehouse.githooks\n"
  end

  @tag scenario: "testing/FR-1069/S1"
  test "testing/FR-1069/S1 a stamp from the lane preparation runs the steps it does not name",
       ctx do
    File.mkdir_p!(Path.join(ctx.worktree, "deps"))
    stamp!(ctx.worktree, lock_hash(ctx.worktree) <> " test deps.get\n")

    assert {"", 0} = session(ctx, ctx.worktree)

    assert File.read!(ctx.log) == "wt test compile\nwt test gatehouse.githooks\n"

    assert File.read!(Path.join(ctx.worktree, "_build/gatehouse_prepared")) ==
             lock_hash(ctx.worktree) <> " test #{@steps}\n"
  end

  @tag scenario: "testing/FR-1069/S2"
  test "testing/FR-1069/S2 a full stamp runs only gatehouse.githooks", ctx do
    File.mkdir_p!(Path.join(ctx.worktree, "deps"))
    stamp!(ctx.worktree, lock_hash(ctx.worktree) <> " test #{@steps}\n")

    assert {"", 0} = session(ctx, ctx.worktree)
    assert File.read!(ctx.log) == "wt test gatehouse.githooks\n"
  end

  @tag subject: "testing/FR-1069"
  test "a stamp in the old two-field form names no step, so the checkout prepares fully", ctx do
    File.mkdir_p!(Path.join(ctx.worktree, "deps"))
    stamp!(ctx.worktree, lock_hash(ctx.worktree) <> " test\n")

    assert {"", 0} = session(ctx, ctx.worktree)

    assert File.read!(ctx.log) ==
             "wt test deps.get\nwt test compile\nwt test gatehouse.githooks\n"
  end
end
