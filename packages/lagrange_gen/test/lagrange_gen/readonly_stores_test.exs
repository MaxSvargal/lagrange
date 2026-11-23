defmodule LagrangeGen.ReadonlyStoresTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Lessons
  alias Gatehouse.OpenSpec.ProtectedPaths
  alias Mix.Tasks.Lagrange.Lessons, as: Task

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @base Path.expand("../../priv/base/.gatehouse.exs", __DIR__)

  defp hook(root, command) do
    ProtectedPaths.hook(
      JSON.encode!(%{tool_name: "Bash", cwd: root, tool_input: %{command: command}})
    )
  end

  @tag scenario: "coding-loop/FR-712/S1"
  test "a direct append to the lesson journal is refused naming the command; the command appends",
       %{tmp_dir: root} do
    File.cp!(@base, Path.join(root, ".gatehouse.exs"))
    File.mkdir_p!(Path.join(root, "openspec"))
    File.write!(Lessons.ledger(root), "")

    {:ok, rows} = Gatehouse.Store.rows(root)
    readonly = Gatehouse.Config.get(:readonly, [], root)

    for %{merge: "union", path: path} <- rows,
        do: assert(Enum.any?(readonly, &Gatehouse.Glob.match?(&1, path)), "#{path} is writable")

    assert {2, message} = hook(root, "echo row >> openspec/lessons.tsv")
    assert message =~ "`mix lagrange.lessons add`"

    add = ["add", "claim: overstated", "--source", "review", "--cost", "20"]
    assert {0, ""} = hook(root, Enum.join(["mix", "lagrange.lessons" | add], " "))

    env = %{"GATEHOUSE_CHANGE" => "x", "GATEHOUSE_TASK" => "1.1", "LAGRANGE_SESSION_ID" => "s-1"}

    Task.run(add,
      root: root,
      dir: Path.join(root, "cache"),
      env: env,
      shell: Mix.Shell.Process
    )

    assert [%{signature: "claim: overstated"} = row] = Lessons.read(Lessons.ledger(root))
    assert %{"change" => "x", "task" => "1.1", "session" => "s-1"} = row.identity
  end
end
