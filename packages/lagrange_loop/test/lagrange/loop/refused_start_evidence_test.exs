# protects: coding-loop/FR-315 each change validates at the ref it starts from, and a refused start records the base commit it checked and each change that failed at its commit.
defmodule Lagrange.Loop.RefusedStartEvidenceTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.Runner

  defp validate(dir, change) do
    cond do
      change == "a" -> {:error, "a fails openspec validate --strict: Missing spec"}
      File.dir?(Path.join([dir, "openspec/changes", change])) -> :ok
      true -> {:error, "#{change} fails openspec validate --strict: Unknown item '#{change}'."}
    end
  end

  defp refuse!(root, changes, opts) do
    Runner.run(
      root,
      changes,
      Keyword.merge(
        [
          mode: :code,
          base: "main",
          preflight: [validate: &validate/2],
          prepare: false,
          agent: ScriptedAgent,
          agent_opts: [script: ScriptedAgent.start([])]
        ],
        opts
      )
    )
  end

  test "a change of a line validates at its own start ref, not at the first change's branch",
       %{dir: dir} do
    root = repo!(dir, %{"a" => planned()})
    git!(root, ["branch", "side"])
    write!(root, "openspec/changes/b/proposal.md", "# b\n")
    write!(root, "openspec/changes/b/tasks.md", tasks(["1.1 Do b"]))
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "b"])

    assert {:refused, reasons} = refuse!(root, ["a", "b"], from: %{"a" => "side"})
    refute Enum.any?(reasons, &(&1 =~ "Unknown item"))
    assert Enum.any?(reasons, &(&1 =~ "Missing spec"))
  end

  test "a refused start records the base commit it checked and the change that failed",
       %{dir: dir} do
    root = repo!(dir, %{"a" => planned()})
    sha = git!(root, ["rev-parse", "main"])

    assert {:refused, _} = refuse!(root, ["a"], [])

    [event] =
      Lagrange.Loop.Store.Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "refused_start")
      |> Ash.read!()

    assert event.data["base"] == sha
    assert event.data["items"] == [%{"change" => "a", "base" => sha}]
  end
end
