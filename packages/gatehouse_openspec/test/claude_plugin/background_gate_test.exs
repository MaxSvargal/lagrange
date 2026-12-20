defmodule Gatehouse.OpenSpec.ClaudePlugin.BackgroundGateTest do
  @moduledoc """
  The commit gate runs beside the agent (`testing/FR-1033`): the plugin's
  `PreToolUse` hook keeps the guards and the red-verdict warning in front of
  a commit, and its `PostToolUse` hook starts the rest of the gate detached,
  recording the verdict by tree hash. `mix` is a stub whose gate waits until
  the file `STUB_HOLD` names exists, when it is set, and fails `format` on `lib/a.ex` while `lib/bad.ex`
  exists; while `lib/env.ex` exists its gate ends `environment` (exit 75),
  with a failed `format` too while `lib/mixed.ex` exists; its plain
  `gatehouse.run precommit` fails while `lib/real_bad.ex` exists; its
  `readonly` step blocks a staged path under `locked/`, and its gate fails
  `compile` while `lib/root_deps.ex` exists and `deps/x` does not.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1033, testing/FR-1207

  alias Gatehouse.Verdicts

  @scripts Path.expand("../../priv/claude_plugin/scripts", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    log = Path.join(dir, "mix.log")

    File.write!(Path.join(bin, "mix"), """
    #!/usr/bin/env bash
    printf '%s|%s|%s\\n' "$PWD" "${GATEHOUSE_ACTOR:-unset}" "$*" >> "#{log}"
    case "$*" in
      "gatehouse.step readonly,test_integrity")
        if git diff --cached --name-only | grep -q '^locked/'; then
          echo 'readonly: locked/a.txt: modified against main, and `readonly:` holds "locked/**"'
          exit 1
        fi ;;
      "precommit --json"|precommit)
        i=0; while [ -n "${STUB_HOLD:-}" ] && [ ! -e "$STUB_HOLD" ] && [ $i -lt 600 ]; do sleep 0.1; i=$((i+1)); done
        for link in _build/*/lib/*/*; do
          if [ -L "$link" ] && [ ! -e "$link" ]; then
            printf '{"name":"compile","status":"failed","findings":[{"file":"%s","line":null,"message":"dangles"}],"fix":""}\\n' "$link"
            exit 1
          fi
        done
        if [ -f lib/root_deps.ex ] && [ ! -d deps/x ]; then
          echo '{"name":"compile","status":"failed","findings":[{"file":"deps/x","line":null,"message":"not available"}],"fix":""}'
          exit 1
        fi
        if [ -f lib/noisy.ex ]; then
          printf 'noisy first line\\ncould not compile dependency :lagrange_engine\\n'
          exit 1
        fi
        if [ -f lib/bad.ex ]; then
          echo '{"name":"format","status":"failed","findings":[{"file":"lib/a.ex","line":null,"message":"not formatted"}],"fix":"run mix format"}'
          exit 1
        fi
        if [ -f lib/env.ex ]; then
          echo '{"name":"gettext","status":"environment","kind":"deps","findings":[{"file":null,"line":null,"message":"* telemetry (Hex package)"}],"fix":""}'
          echo '{"name":"boundary.packages","status":"blocked","kind":"environment","findings":[],"fix":""}'
          [ -f lib/mixed.ex ] && echo '{"name":"format","status":"failed","findings":[{"file":"lib/a.ex","line":null,"message":"not formatted"}],"fix":""}'
          exit 75
        fi
        echo '{"name":"format","status":"ok","findings":[],"fix":""}' ;;
      "gatehouse.run precommit")
        if [ -f lib/real_bad.ex ]; then
          echo 'format: lib/real_bad.ex is not formatted'
          exit 1
        fi ;;
    esac
    exit 0
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)

    project = Path.join(dir, "project")
    project!(project)

    {:ok, bin: bin, log: log, project: project}
  end

  defp project!(project) do
    File.mkdir_p!(Path.join(project, "lib"))
    File.mkdir_p!(Path.join(project, "locked"))
    File.write!(Path.join(project, ".gatehouse.exs"), ~s([readonly: ["locked/**"]]\n))
    File.write!(Path.join(project, "lib/a.ex"), "defmodule A, do: nil\n")
    File.write!(Path.join(project, "locked/a.txt"), "held\n")
    git!(project, ["init", "-q", "-b", "main"])
    git!(project, ["config", "user.name", "t"])
    git!(project, ["config", "user.email", "t@t"])
    git!(project, ["add", "-A"])
    git!(project, ["commit", "-qm", "base"])
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp env(ctx, extra) do
    [
      {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
      {"TMPDIR", ctx.tmp_dir},
      {"GATEHOUSE_LOOP", nil},
      {"GATEHOUSE_ACTOR", nil},
      {"STUB_HOLD", nil},
      {"LAGRANGE_ORCHESTRATOR", nil}
    ] ++ extra
  end

  defp hook(ctx, script, command, extra) do
    input = Path.join(ctx.tmp_dir, "input-#{System.unique_integer([:positive])}.json")
    File.write!(input, JSON.encode!(%{tool_input: %{command: command}, cwd: ctx.project}))

    System.cmd("bash", ["-c", ~s("$0" < "$1" 2>&1), Path.join(@scripts, script), input],
      env: env(ctx, extra)
    )
  end

  # What an agent's `git commit` does under the plugin: the PreToolUse hook,
  # the commit when it passes, then the PostToolUse hook. The time it took
  # and the front hook's refusal, if any.
  defp agent_commit(ctx, file, message, extra \\ []) do
    File.write!(Path.join(ctx.project, file), message <> "\n")
    git!(ctx.project, ["add", "-A"])
    command = "git commit -qm #{message}"
    started = System.monotonic_time(:millisecond)

    result =
      case hook(ctx, "precommit.sh", command, extra) do
        {_, 0} ->
          git!(ctx.project, ["commit", "-qm", message])
          {_, 0} = hook(ctx, "background-gate.sh", command, extra)
          :ok

        {output, 2} ->
          {:refused, output}
      end

    {result, System.monotonic_time(:millisecond) - started}
  end

  defp tree(ctx), do: git!(ctx.project, ["rev-parse", "HEAD^{tree}"])

  defp await_verdict(ctx, tree, deadline_ms) do
    await(ctx, tree, System.monotonic_time(:millisecond) + deadline_ms)
  end

  defp await(ctx, tree, until) do
    cond do
      verdict = Verdicts.fetch(ctx.project, tree, "precommit") ->
        verdict

      System.monotonic_time(:millisecond) > until ->
        nil

      true ->
        Process.sleep(200)
        await(ctx, tree, until)
    end
  end

  defp gate_runs(ctx) do
    case File.read(ctx.log) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            [dir, actor, args] = String.split(line, "|", parts: 3),
            args in ["precommit --json", "precommit"],
            do: {dir, actor}

      {:error, _} ->
        []
    end
  end

  @tag timeout: 120_000
  @tag scenario: "testing/FR-1033/S1"
  test "testing/FR-1033/S1 a commit returns at once and its verdict lands later", ctx do
    # By order, not the clock: the gate holds until the test writes `hold`,
    # so a commit that waited for its gate never returns and meets the
    # test's timeout.
    hold = Path.join(ctx.tmp_dir, "hold")
    assert {:ok, _elapsed} = agent_commit(ctx, "lib/b.ex", "b", [{"STUB_HOLD", hold}])

    tree = tree(ctx)
    assert git!(ctx.project, ["log", "-1", "--format=%s"]) == "b"
    assert Verdicts.fetch(ctx.project, tree, "precommit") == nil

    File.write!(hold, "")
    assert %{"status" => "ok", "commit" => commit} = await_verdict(ctx, tree, 110_000)
    assert commit == git!(ctx.project, ["rev-parse", "HEAD"])

    # The gate ran once, as the agent, outside the agent's worktree.
    assert [{dir, "agent"}] = gate_runs(ctx)
    refute dir == ctx.project
  end

  @tag scenario: "testing/FR-1033/S2"
  test "testing/FR-1033/S2 a commit over a red verdict goes on with a warning naming it, the step and the file",
       ctx do
    assert {:ok, _} = agent_commit(ctx, "lib/bad.ex", "bad")
    red = git!(ctx.project, ["rev-parse", "HEAD"])
    assert %{"status" => "failed"} = await_verdict(ctx, tree(ctx), 30_000)
    File.write!(Path.join(ctx.project, "lib/c.ex"), "c\n")
    git!(ctx.project, ["add", "-A"])

    assert {output, 0} = hook(ctx, "precommit.sh", "git commit -qm c", [])
    assert output =~ "Warning: commit " <> String.slice(red, 0, 12)
    assert output =~ "format"
    assert output =~ "lib/a.ex"
  end

  test "an amend of the red commit builds on its parent and passes", ctx do
    assert {:ok, _} = agent_commit(ctx, "lib/bad.ex", "bad")
    assert %{"status" => "failed"} = await_verdict(ctx, tree(ctx), 30_000)

    assert {_, 0} = hook(ctx, "precommit.sh", "git commit --amend --no-edit", [])
  end

  @tag scenario: "testing/FR-1033/S3"
  test "testing/FR-1033/S3 a readonly guard runs first, as the agent", ctx do
    head = git!(ctx.project, ["rev-parse", "HEAD"])

    assert {{:refused, output}, _} = agent_commit(ctx, "locked/a.txt", "edit")
    assert output =~ "locked/a.txt"
    assert output =~ "readonly"
    assert git!(ctx.project, ["rev-parse", "HEAD"]) == head
    assert File.read!(ctx.log) =~ "|agent|gatehouse.step readonly,test_integrity\n"
    assert gate_runs(ctx) == []
  end

  @tag scenario: "testing/FR-1033/S3"
  test "testing/FR-1033/S3 an orchestrator session runs the guards as the orchestrator", ctx do
    File.write!(Path.join(ctx.project, "lib/o.ex"), "o\n")
    git!(ctx.project, ["add", "-A"])

    assert {_, 0} =
             hook(ctx, "precommit.sh", "git commit -qm o", [{"LAGRANGE_ORCHESTRATOR", "1"}])

    assert File.read!(ctx.log) =~ "|orchestrator|gatehouse.step readonly,test_integrity\n"
  end

  @tag scenario: "testing/FR-1033/S4"
  test "testing/FR-1033/S4 under the coding loop the commit is made and no gate starts", ctx do
    head = git!(ctx.project, ["rev-parse", "HEAD"])
    assert {:ok, _} = agent_commit(ctx, "lib/b.ex", "b", [{"GATEHOUSE_LOOP", "1"}])
    refute git!(ctx.project, ["rev-parse", "HEAD"]) == head

    # The hook queues a commit before it starts the worker, and queued nothing.
    queue = Path.join(Path.dirname(Verdicts.path(ctx.project)), "background")
    refute File.exists?(queue)
    assert gate_runs(ctx) == []
  end

  # A green `mix precommit` of the staged tree, recorded as it records it,
  # then the commit and the PostToolUse hook: the tree it checked and the
  # hook's output.
  defp land_after_precommit(ctx, edit) do
    File.write!(Path.join(ctx.project, "lib/b.ex"), "b\n")
    git!(ctx.project, ["add", "-A"])
    checked = git!(ctx.project, ["write-tree"])
    :ok = Verdicts.record(ctx.project, %{tree: checked, gate: "precommit", status: "ok"})
    edit.()
    git!(ctx.project, ["commit", "-qm", "b"])
    {out, 0} = hook(ctx, "background-gate.sh", "git commit -qm b", [])
    {checked, out}
  end

  defp await_runs(ctx, until \\ System.monotonic_time(:millisecond) + 30_000) do
    cond do
      gate_runs(ctx) != [] ->
        :ran

      System.monotonic_time(:millisecond) > until ->
        :idle

      true ->
        Process.sleep(200)
        await_runs(ctx, until)
    end
  end

  @tag scenario: "testing/FR-1113/S1"
  test "testing/FR-1113/S1 a tree mix precommit passed is not run again on commit", ctx do
    {checked, out} = land_after_precommit(ctx, fn -> :ok end)

    assert tree(ctx) == checked
    assert out =~ "precommit: passed on tree #{String.slice(checked, 0, 12)}"
    queue = Path.join(Path.dirname(Verdicts.path(ctx.project)), "background")
    refute File.exists?(queue)
    assert gate_runs(ctx) == []
  end

  @tag scenario: "testing/FR-1113/S2"
  test "testing/FR-1113/S2 an extra staged edit makes the commit run the gate", ctx do
    {checked, out} =
      land_after_precommit(ctx, fn ->
        File.write!(Path.join(ctx.project, "lib/c.ex"), "c\n")
        git!(ctx.project, ["add", "-A"])
      end)

    refute tree(ctx) == checked
    refute out =~ "passed on tree"
    assert await_runs(ctx) == :ran
  end

  @tag scenario: "testing/FR-1113/S3"
  test "testing/FR-1113/S3 an unstaged edit to a tracked file makes the commit run the gate",
       ctx do
    {checked, out} =
      land_after_precommit(ctx, fn -> File.write!(Path.join(ctx.project, "lib/a.ex"), "x\n") end)

    assert tree(ctx) == checked
    refute out =~ "passed on tree"
    assert await_runs(ctx) == :ran
  end

  test "a commit through `git -C` is judged in the checkout it names", ctx do
    File.write!(Path.join(ctx.project, "lib/b.ex"), "b\n")
    git!(ctx.project, ["add", "-A"])
    git!(ctx.project, ["commit", "-qm", "b"])
    input = Path.join(ctx.tmp_dir, "elsewhere.json")

    File.write!(
      input,
      # Quoted as a shell command must be: the test's directory name holds
      # backquotes, which the hook reads as a command substitution.
      JSON.encode!(%{tool_input: %{command: "git -C '#{ctx.project}' commit -qm b"}, cwd: "/"})
    )

    assert {_, 0} =
             System.cmd(
               "bash",
               ["-c", ~s("$0" < "$1"), Path.join(@scripts, "background-gate.sh"), input],
               env: env(ctx, [])
             )

    assert %{"status" => "ok"} = await_verdict(ctx, tree(ctx), 30_000)
  end

  @tag scenario: "testing/FR-1175/S2"
  test "testing/FR-1175/S2 the shadow's build links resolve as in the checkout", ctx do
    shared = Path.join(ctx.tmp_dir, "shared/deps")
    File.mkdir_p!(Path.join(shared, "x/include"))
    project = Path.join(ctx.tmp_dir, "nest/project")
    project!(project)
    ctx = %{ctx | project: project}
    File.write!(Path.join(project, ".gitignore"), "_build/\ndeps\n")
    File.ln_s!(shared, Path.join(project, "deps"))
    lib = Path.join(project, "_build/test/lib")
    File.mkdir_p!(Path.join(lib, "x"))
    File.mkdir_p!(Path.join(lib, "y"))

    # Mix's two forms: through the real path of a linked `deps/`, and into
    # the checkout's own `deps/`.
    File.ln_s!("../../../../../../shared/deps/x/include", Path.join(lib, "x/include"))
    File.ln_s!("../../../../deps/x/include", Path.join(lib, "y/include"))

    assert {:ok, _} = agent_commit(ctx, "lib/b.ex", "b")
    assert %{"status" => "ok"} = await_verdict(ctx, tree(ctx), 30_000)

    # A shadow kept from an earlier commit is repaired too.
    shadow = Path.wildcard(Path.join(ctx.tmp_dir, "gatehouse-shadow-*/_build/test/lib/x"))
    for dir <- shadow, do: File.rm!(Path.join(dir, "include"))
    for dir <- shadow, do: File.ln_s!("../../../../gone", Path.join(dir, "include"))
    assert [_] = shadow

    assert {:ok, _} = agent_commit(ctx, "lib/c.ex", "c")
    assert %{"status" => "ok"} = await_verdict(ctx, tree(ctx), 30_000)
  end

  test "a project naming its deps by path from its root finds them in the shadow", ctx do
    File.write!(Path.join(ctx.project, ".gitignore"), "_build/\ndeps/\n")
    File.mkdir_p!(Path.join(ctx.project, "deps/x"))

    assert {:ok, _} = agent_commit(ctx, "lib/root_deps.ex", "a")
    assert %{"status" => "ok"} = await_verdict(ctx, tree(ctx), 30_000)

    assert {:ok, _} = agent_commit(ctx, "lib/c.ex", "c")
    assert %{"status" => "ok"} = await_verdict(ctx, tree(ctx), 30_000)
  end

  @tag scenario: "testing/FR-1207/S1"
  test "testing/FR-1207/S1 a failed run keeps its whole output in a log the verdict names and drops the shadow build",
       ctx do
    File.mkdir_p!(Path.join(ctx.project, "_build/test/lib/x"))
    File.write!(Path.join(ctx.project, ".gitignore"), "_build/\ndeps\n")
    File.write!(Path.join(ctx.project, "_build/test/lib/x/x.beam"), "beam")

    assert {:ok, _} = agent_commit(ctx, "lib/noisy.ex", "noisy")

    assert %{"status" => "failed", "log" => log, "failed" => [%{"finding" => finding}]} =
             await_verdict(ctx, tree(ctx), 30_000)

    assert File.read!(log) =~ "noisy first line"
    assert File.read!(log) =~ "could not compile dependency :lagrange_engine"
    assert finding =~ "could not compile dependency :lagrange_engine"
    assert finding =~ log
    assert Path.wildcard(Path.join(ctx.tmp_dir, "gatehouse-shadow-*/_build")) == []
  end

  # A subagent's hook input: the same command and cwd, with `agent_id`.
  defp agent_hook(ctx, script, command) do
    input = Path.join(ctx.tmp_dir, "agent-#{System.unique_integer([:positive])}.json")

    File.write!(
      input,
      JSON.encode!(%{tool_input: %{command: command}, cwd: ctx.project, agent_id: "a1"})
    )

    System.cmd("bash", ["-c", ~s("$0" < "$1" 2>&1), Path.join(@scripts, script), input],
      env: env(ctx, [])
    )
  end

  @tag scenario: "testing/FR-1033/S3"
  test "testing/FR-1033/S3 a subagent's commit starts no guard boot and queues no gate", ctx do
    File.write!(Path.join(ctx.project, "lib/b.ex"), "b\n")
    git!(ctx.project, ["add", "-A"])

    assert {_, 0} = agent_hook(ctx, "precommit.sh", "git commit -qm b")
    git!(ctx.project, ["commit", "-qm", "b"])
    assert {_, 0} = agent_hook(ctx, "background-gate.sh", "git commit -qm b")

    refute File.exists?(ctx.log)
    queue = Path.join(Path.dirname(Verdicts.path(ctx.project)), "background")
    refute File.exists?(queue)
  end

  test "a subagent's commit over a red verdict goes on with a warning", ctx do
    assert {:ok, _} = agent_commit(ctx, "lib/bad.ex", "bad")
    assert %{"status" => "failed"} = await_verdict(ctx, tree(ctx), 30_000)
    File.write!(Path.join(ctx.project, "lib/c.ex"), "c\n")
    git!(ctx.project, ["add", "-A"])

    assert {output, 0} = agent_hook(ctx, "precommit.sh", "git commit -qm c")
    assert output =~ "red precommit verdict"
  end

  defp raw_verdict(ctx, tree, until \\ System.monotonic_time(:millisecond) + 30_000) do
    row =
      ctx.project
      |> Verdicts.all()
      |> Enum.filter(&(&1["tree"] == tree and &1["gate"] == "precommit"))
      |> List.last()

    cond do
      row -> row
      System.monotonic_time(:millisecond) > until -> nil
      true -> Process.sleep(200) && raw_verdict(ctx, tree, until)
    end
  end

  defp real_runs(ctx) do
    for line <- String.split(File.read!(ctx.log), "\n", trim: true),
        [dir, _actor, "gatehouse.run precommit"] <- [String.split(line, "|", parts: 3)],
        do: dir
  end

  @tag scenario: "testing/FR-1059/S5"
  @tag subject: "testing/FR-1059/S5/shadow-environment-is-inconclusive"
  test "a shadow run only the environment failed is inconclusive, and the next commit is checked in the checkout",
       ctx do
    assert {:ok, _} = agent_commit(ctx, "lib/env.ex", "env")
    tree = tree(ctx)

    assert %{"status" => "inconclusive", "failed" => failed} = raw_verdict(ctx, tree)
    assert %{"step" => "gettext", "finding" => "deps: " <> _} = hd(failed)
    assert Verdicts.fetch(ctx.project, tree, "precommit") == nil

    assert {:ok, _} = agent_commit(ctx, "lib/c.ex", "c")
    assert real_runs(ctx) == [ctx.project]
  end

  @tag scenario: "testing/FR-1059/S5"
  @tag subject: "testing/FR-1059/S5/inconclusive-parent-real-red-warns"
  test "over an inconclusive verdict a failing check in the checkout warns and the commit goes on",
       ctx do
    assert {:ok, _} = agent_commit(ctx, "lib/env.ex", "env")
    assert %{"status" => "inconclusive"} = raw_verdict(ctx, tree(ctx))
    File.write!(Path.join(ctx.project, "lib/real_bad.ex"), "bad\n")
    git!(ctx.project, ["add", "-A"])

    assert {output, 0} = hook(ctx, "precommit.sh", "git commit -qm bad", [])
    assert output =~ "lib/real_bad.ex is not formatted"
    assert output =~ "Warning: precommit fails in this checkout"
    refute output =~ "red precommit verdict"
  end

  @tag scenario: "testing/FR-1059/S5"
  @tag subject: "testing/FR-1059/S5/real-finding-beside-environment-stays-red"
  test "a real finding beside an environment failure stays red and warns", ctx do
    File.write!(Path.join(ctx.project, "lib/mixed.ex"), "m\n")
    assert {:ok, _} = agent_commit(ctx, "lib/env.ex", "env")

    assert %{"status" => "failed", "failed" => [%{"step" => "format"}]} =
             await_verdict(ctx, tree(ctx), 30_000)

    File.write!(Path.join(ctx.project, "lib/c.ex"), "c\n")
    git!(ctx.project, ["add", "-A"])

    assert {output, 0} = hook(ctx, "precommit.sh", "git commit -qm c", [])
    assert output =~ "red precommit verdict"
    assert real_runs(ctx) == []
  end
end
