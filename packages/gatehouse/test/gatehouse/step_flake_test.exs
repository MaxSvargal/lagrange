defmodule Gatehouse.StepFlakeTest do
  # protects: a gate step that fails, then passes in the next run of that gate on the same tree, is one step_flake event (testing/FR-1083)
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.{Catches, Events, Gates, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A gate whose one step fails while the untracked `flag` file exists.
  defp gate(repo) do
    flag = Path.join(repo, "flag")

    run = fn _argv ->
      if File.exists?(flag), do: {:error, "flag present"}, else: :ok
    end

    results = Gates.run([%Step{name: "flaky", run: run, fix: {:edit, "x"}}])
    Catches.record(repo, "precommit", results, env: %{})
    Enum.map(results, & &1.status)
  end

  defp step_flakes(repo), do: Events.read(repo, with_test: true, kind: "step_flake")

  @tag subject: "testing/FR-1083/S3"
  test "a step flake needs the same tree", %{tmp_dir: tmp} do
    same = Path.join(tmp, "same")
    File.mkdir_p!(same)
    repo!(same, %{".gitignore" => "flag\n", "a.txt" => "a\n"})

    File.write!(Path.join(same, "flag"), "")
    assert gate(same) == [:failed]
    File.rm!(Path.join(same, "flag"))
    assert gate(same) == [:ok]

    assert [%{"source" => "precommit", "data" => data}] = step_flakes(same)
    assert %{"gate" => "precommit", "step" => "flaky"} = data

    changed = Path.join(tmp, "changed")
    File.mkdir_p!(changed)
    repo!(changed, %{".gitignore" => "flag\n", "a.txt" => "a\n"})

    File.write!(Path.join(changed, "flag"), "")
    assert gate(changed) == [:failed]
    File.rm!(Path.join(changed, "flag"))
    File.write!(Path.join(changed, "a.txt"), "b\n")
    assert gate(changed) == [:ok]

    assert step_flakes(changed) == []
  end
end
