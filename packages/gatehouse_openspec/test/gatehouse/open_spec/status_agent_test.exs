defmodule Gatehouse.OpenSpec.StatusAgentTest do
  # protects: an agent's diff never sets a change to approved, read from GATEHOUSE_ACTOR (verification/FR-1009)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Status, Tree}

  @moduletag :tmp_dir

  setup %{tmp_dir: root} do
    config(root, [])
    change(root, "own")
    change(root, "other", %{".openspec.yaml" => "status: approved\n"})
    git_init(root)
    commit(root, "base")
    git(root, ~w(checkout -q -b lane))
    put(root, "openspec/changes/own/.openspec.yaml", "status: approved\n")
    commit(root, "a coder approves its own change")
    :ok
  end

  defp findings(root, actor, base \\ "main"),
    do: Status.approval_findings(Tree.load(root), actor, base)

  @tag scenario: "verification/FR-1009/S1"
  test "an agent's diff that sets approved fails naming the change; a person or the runner passes",
       %{tmp_dir: root} do
    assert [finding] = findings(root, :agent)
    assert finding.file == "openspec/changes/own/.openspec.yaml"
    assert finding.message =~ "own: an agent's diff sets `status: approved` (draft at main)"

    assert findings(root, :person) == []
    assert findings(root, :runner) == []
  end

  test "an uncommitted approval is the agent's diff too, and a base git cannot read finds nothing",
       %{tmp_dir: root} do
    git(root, ~w(checkout -q main))
    git(root, ~w(checkout -q -b fresh))
    put(root, "openspec/changes/own/.openspec.yaml", "status: approved\n")

    assert [_] = findings(root, :agent)
    assert findings(root, :agent, "no-such-ref") == []
  end

  @tag scenario: "verification/FR-1009/S1"
  test "the status task reads the actor from GATEHOUSE_ACTOR", %{tmp_dir: root} do
    assert {output, status} = status_task(root, "agent")
    assert status != 0
    assert output =~ "own: an agent's diff sets `status: approved`"

    assert {_output, 0} = status_task(root, "")
    assert {_output, 0} = status_task(root, "runner")
  end

  defp status_task(root, actor) do
    run =
      ~s|Application.put_env(:gatehouse, :root, System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.status", [])|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: Path.expand("../../..", __DIR__),
      env: [{"GATEHOUSE_ACTOR", actor}, {"FIXTURE_ROOT", root}, {"MIX_ENV", "test"}],
      stderr_to_stdout: true
    )
  end
end
