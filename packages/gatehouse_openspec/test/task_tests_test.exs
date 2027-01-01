defmodule Gatehouse.OpenSpec.TaskTestsTest do
  @moduledoc "The test files `mix gatehouse.handback --quick --tests` runs (`gates/FR-2003`)."
  use ExUnit.Case, async: true

  # protects: gates/FR-2003, Gatehouse.OpenSpec.TaskTests

  alias Gatehouse.OpenSpec.{TaskTests, TreeFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks """
  - [x] 1.1 Done before
    Verify: `mix test test/old_test.exs`
  - [ ] 1.2 Reads test/named_only_test.exs
    Verify: `cd packages/x && mix test test/a_test.exs test/a_test.exs:12` and `b_test.exs`.
  - [ ] 1.3 Open
    Verify: `mix test test/open_test.exs`
  - [ ] 1.4 Names a lost file
    Verify: `mix test test/gone_test.exs`
  """

  @tag scenario: "gates/FR-2003/S5"
  test "gates/FR-2003/S5 are those named after Verify by a task ticked since the base", %{
    tmp_dir: dir
  } do
    path = "openspec/changes/c/tasks.md"
    files = ~w(packages/x/test/a_test.exs packages/y/test/a_test.exs packages/y/test/b_test.exs)
    for file <- files, do: TreeFixture.put(dir, file, "")
    TreeFixture.put(dir, path, @tasks)
    TreeFixture.git_init(dir)
    TreeFixture.commit(dir, "base")
    TreeFixture.git(dir, ["checkout", "-q", "-b", "lane/x"])
    assert TaskTests.files(dir, "main") == []

    TreeFixture.put(dir, path, String.replace(@tasks, ~r/\[ \] (1\.[24])/, "[x] \\1"))

    assert TaskTests.files(dir, "main") ==
             ~w(packages/x/test/a_test.exs packages/y/test/b_test.exs test/gone_test.exs)
  end
end
