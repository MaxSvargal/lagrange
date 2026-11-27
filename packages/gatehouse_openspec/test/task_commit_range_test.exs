defmodule Gatehouse.OpenSpec.TaskCommitRangeTest do
  # protects: coding-loop/FR-237 - a commit of several ticked tasks with no subject given takes the change's title and `<first id> to <last id>`, with a `Task:` trailer for each task
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.TaskCommit

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @change "pace-calls-per-connection"
  @tasks "openspec/changes/#{@change}/tasks.md"
  @coauthor "Co-Authored-By: M <m@example.com>"

  defp tasks(box) do
    lines =
      if box == "x",
        do:
          "  Fault-injection: lib/pace.ex -- never wait\n  Caught-by: test/pace_test.exs -- calls burst\n",
        else: ""

    """
    ## 1. Pace

    - [#{box}] 1.1 Count the calls of each connection in a window
    #{lines}- [#{box}] 1.2 Wait out the window when a connection is over its share
    #{lines}
    ## 2. Docs

    - [#{box}] 2.1 Describe the pacing in the guide
    #{lines}
    """
  end

  defp body(root) do
    {out, 0} = System.cmd("git", ~w(log -1 --format=%B), cd: root)
    out
  end

  @tag scenario: "coding-loop/FR-237/S11"
  test "several tasks name the first and the last", %{tmp_dir: root} do
    config(root, [])
    change(root, @change, %{"tasks.md" => tasks(" ")})
    git_init(root)
    commit(root, "Base")
    put(root, "lib/pace.ex", "defmodule Pace do\nend\n")
    put(root, @tasks, tasks("x"))
    git(root, ["add", "lib/pace.ex", @tasks])

    assert {:ok, _sha} = TaskCommit.commit_ticked(root, @change, [@coauthor])

    [subject | _] = String.split(body(root), "\n")
    assert subject == "Pace calls per connection 1.1 to 2.1"
    assert body(root) =~ "\n\nChange: #{@change}\nTask: 1.1\nTask: 1.2\nTask: 2.1\n#{@coauthor}\n"
  end
end
