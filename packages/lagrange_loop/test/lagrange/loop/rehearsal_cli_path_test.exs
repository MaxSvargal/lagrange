# protects: coding-loop/FR-420 a rehearsal finds the agent CLI in the account's own
# ~/.local/bin when PATH lacks it, and a refusal names both places it looked.
defmodule Lagrange.Loop.RehearsalCliPathTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Rehearsal

  @name "lagrange-rehearsal-local-bin-cli"

  defp checkout!(dir) do
    root = Path.join(dir, "checkout")
    write!(root, "packages/lagrange_loop/lib/a.ex", "defmodule A, do: nil\n")
    write!(root, "openspec/changes/c/tasks.md", "- [ ] 1.1 Do\n")
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    root
  end

  defp rehearse(dir, home) do
    root = checkout!(dir)
    script = ScriptedAgent.start([%{write: %{"lib/a.ex" => "defmodule A do end\n"}}])

    result =
      Rehearsal.run(root, "c",
        model: "haiku",
        scratch: Path.join(dir, "scratch"),
        home: home,
        agent: ScriptedAgent,
        agent_opts: [script: script, executable: @name, auth: :ok]
      )

    {result, ScriptedAgent.requests(script)}
  end

  @tag scenario: "coding-loop/FR-420/S1"
  test "a CLI only in HOME's .local/bin gives the rehearsal its version", %{dir: dir} do
    home = Path.join(dir, "home")
    bin = Path.join([home, ".local", "bin"])
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, @name), "#!/bin/sh\necho '2.1.77 (Claude Code)'\n")
    File.chmod!(Path.join(bin, @name), 0o755)
    refute System.find_executable(@name)

    {result, requests} = rehearse(dir, home)

    assert {:ok, :converged, path} = result
    assert File.read!(path) =~ ~r/^cli: 2\.1\.77$/m
    assert [_] = requests
  end

  @tag scenario: "coding-loop/FR-420/S2"
  test "no CLI on PATH nor in HOME's .local/bin refuses naming both", %{dir: dir} do
    home = Path.join(dir, "home")
    File.mkdir_p!(Path.join([home, ".local", "bin"]))

    {result, requests} = rehearse(dir, home)

    assert {:error, text} = result
    assert text =~ "PATH"
    assert text =~ Path.join([home, ".local", "bin"])
    assert requests == []
  end
end
