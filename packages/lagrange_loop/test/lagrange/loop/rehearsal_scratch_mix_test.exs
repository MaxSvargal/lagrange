# protects: coding-loop/FR-869 the rehearsal's scratch repository is a Mix project in which the
# commands the coder's prompt orders run, so a coder has no missing project to report as a blocker.
defmodule Lagrange.Loop.RehearsalScratchMixTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Prompt, Rehearsal}

  @unset for name <- ~w(MIX_ENV MIX_BUILD_PATH MIX_BUILD_ROOT MIX_DEPS_PATH MIX_EXS MIX_TARGET),
             do: {name, nil}

  defp checkout!(dir) do
    root = Path.join(dir, "checkout")
    write!(root, "packages/lagrange_loop/lib/a.ex", "defmodule A, do: nil\n")
    write!(root, "openspec/changes/c/tasks.md", "- [ ] 1.1 Do\n")
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    root
  end

  defp cli!(dir) do
    path = Path.join(dir, "fake-claude")
    File.write!(path, "#!/bin/sh\necho '2.1.0 (Claude Code)'\n")
    File.chmod!(path, 0o755)
    path
  end

  defp rehearse(dir, run) do
    script = ScriptedAgent.start([%{run: run}])

    Rehearsal.run(checkout!(dir), "c",
      model: "haiku",
      scratch: Path.join(dir, "scratch"),
      agent: ScriptedAgent,
      agent_opts: [script: script, executable: cli!(dir)]
    )
  end

  defp mix(cwd, args),
    do: System.cmd("mix", args, cd: cwd, stderr_to_stdout: true, env: @unset)

  @tag timeout: 300_000
  @tag scenario: "coding-loop/FR-869/S1"
  test "the commands the coder's prompt orders run in the scratch checkout", %{dir: dir} do
    ordered =
      ~r/`mix ([a-z._]+(?: --[a-z]+ [A-Z]+)?)`/
      |> Regex.scan(Prompt.system(), capture: :all_but_first)
      |> List.flatten()
      |> Enum.uniq()

    assert "format" in ordered
    assert "gatehouse.affected --since HEAD" in ordered
    test = self()

    result =
      rehearse(dir, fn request ->
        write!(request.cwd, "lib/a.ex", "defmodule A do   end\n")
        outs = for line <- ordered, do: {line, mix(request.cwd, String.split(line))}
        send(test, {:ran, outs, File.read!(Path.join(request.cwd, "lib/a.ex"))})
      end)

    assert {:ok, :converged, _path} = result
    assert_received {:ran, outs, text}
    for {line, {out, code}} <- outs, do: assert(code == 0, "mix #{line} exits #{code}: #{out}")
    assert text == "defmodule A do\nend\n"
  end

  @tag timeout: 300_000
  @tag scenario: "coding-loop/FR-869/S2"
  test "a compile in the scratch checkout adds nothing to the task's diff", %{dir: dir} do
    test = self()

    result =
      rehearse(dir, fn request ->
        write!(request.cwd, "lib/a.ex", "defmodule A do\nend\n")
        compiled = mix(request.cwd, ["compile"])
        send(test, {:ran, compiled, git!(request.cwd, ["status", "--porcelain", "-uall"])})
      end)

    assert {:ok, :converged, _path} = result
    assert_received {:ran, {out, code}, status}
    assert code == 0, out
    assert String.split(status, "\n", trim: true) == ["?? lib/a.ex"]
  end
end
