defmodule Lagrange.Loop.CoderToolsTest do
  # protects: a coder turn loads only the tools a coder calls, from the one
  # list the role prompt and the reviewer share.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.Cli
  alias Lagrange.Loop.{Reviewer, RolePrompt}

  # No Monitor under the default `turn_waits` (`coding-loop/FR-481`).
  @list "Read,Edit,Write,Bash,Grep,Glob,Skill,Agent,TaskStop"

  @tag scenario: "coding-loop/FR-247/S1"
  test "the coder's CLI arguments carry the allow-list", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    {{:ok, :converged, _}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    [first | _] = ScriptedAgent.requests(script)
    args = Cli.args(first, "id")

    assert [@list] == args |> Enum.drop_while(&(&1 != "--tools")) |> Enum.drop(1) |> Enum.take(1)
    assert first.prompt =~ "Tools: Read, Edit, Write, Bash, Grep, Glob, Skill, Agent, TaskStop"
  end

  @tag scenario: "coding-loop/FR-247/S2"
  test "the reviewer's list is the role prompt's" do
    assert Reviewer.tools() == RolePrompt.tools(:reviewer)
    assert Reviewer.tools() == "Read,Grep,Glob"
  end
end
