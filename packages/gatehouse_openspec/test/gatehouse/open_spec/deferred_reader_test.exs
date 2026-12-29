defmodule Gatehouse.OpenSpec.DeferredReaderTest do
  # protects: a {later:} task keeps no task waiting for its change to land and is never the current one (verification/FR-9167)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.{Ready, Tasks}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp waits(root, tasks) do
    put(root, "openspec/changes/a/tasks.md", tasks)
    for %{kind: :waits, task: task} <- Ready.change(root, "b"), do: task
  end

  test "verification/FR-9167 a task that waits for a change to land does not wait for its later task",
       %{tmp_dir: root} do
    config(root, [])
    put(root, "openspec/changes/b/tasks.md", "- [ ] 1.1 Use it after `a` lands\n")

    assert waits(root, "- [x] 1.1 Build it\n- [ ] 1.2 Check it {later: v3}\n") == []
    assert waits(root, "- [x] 1.1 Build it\n- [ ] 1.2 Check it\n") == ["1.1"]
  end

  test "verification/FR-9167 the current task is the first open one that is not deferred" do
    tasks = Tasks.parse("- [x] 1.1 Build\n- [ ] 1.2 Probe {later: v3}\n- [ ] 1.3 Use\n")

    assert %{id: "1.3"} = Tasks.current(tasks, nil)
  end
end
