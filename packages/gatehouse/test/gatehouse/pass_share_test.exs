defmodule Gatehouse.PassShareTest do
  @moduledoc "An imported pass is scoped to its gate and tree (testing/FR-1218)."
  use ExUnit.Case, async: true
  alias Gatehouse.{Gates, GitFixture, PassImport}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @seat %{target: "proof", path: "/srv/run"}

  @tag scenario: "testing/FR-1218/S1"
  test "a reworded commit can import only a pass of its tree", %{tmp_dir: root} do
    GitFixture.repo!(root, %{"file" => "text", ".gitignore" => "_build/\n"})
    head = Gates.clean_head(root)
    tree = GitFixture.git!(root, ~w(rev-parse HEAD^{tree})) |> String.trim()
    remote = String.duplicate("a", 40)

    runner = fn "proof", "/srv/run/_build/prepush.passed" ->
      {:ok, "prepush\t#{remote}\t#{tree}\n"}
    end

    assert {:ok, _} = PassImport.import_pass("prepush", head, @seat, root, runner: runner)
    assert Gates.passed?(:prepush, head, root)
    assert File.read!(Gates.ledger(:prepush, root)) =~ "from:proof"
  end

  @tag scenario: "testing/FR-1218/S4"
  test "an unavailable host gives no new evidence and preserves a local pass", %{tmp_dir: root} do
    GitFixture.repo!(root, %{"file" => "text", ".gitignore" => "_build/\n"})
    head = Gates.clean_head(root)
    runner = fn _, _ -> {:error, "ssh exited 255"} end
    assert {:error, reason} = PassImport.import_pass("prepush", head, @seat, root, runner: runner)
    assert reason =~ "ssh exited 255"
    refute Gates.passed?(:prepush, head, root)
    :recorded = Gates.record_commit(:prepush, head, root)
    assert {:error, _} = PassImport.import_pass("prepush", head, @seat, root, runner: runner)
    assert Gates.passed?(:prepush, head, root)
  end
end
