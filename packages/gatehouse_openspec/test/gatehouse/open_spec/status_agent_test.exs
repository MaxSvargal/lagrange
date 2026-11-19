defmodule Gatehouse.OpenSpec.StatusAgentTest do
  # protects: an agent's diff never sets a change to approved, read from GATEHOUSE_ACTOR (verification/FR-1009)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Status, Tree}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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

  @tag scenario: "verification/FR-1177/S1"
  test "an approval commit carrying the approve command's trailers is still the agent's",
       %{tmp_dir: root} do
    trailers = "Approved-By: orchestrator\nApproval-Rule: outside-the-escalation-list\nPerson: t"
    git(root, ["commit", "-q", "--amend", "--no-verify", "-m", "Approve own\n\n" <> trailers])

    assert [finding] = findings(root, :agent)
    assert finding.message =~ "own: an agent's diff sets `status: approved` (draft at main)"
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
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.status", [])|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: Path.expand("../../..", __DIR__),
      env: [
        {"GATEHOUSE_ACTOR", actor},
        {"FIXTURE_ROOT", root},
        {"MIX_ENV", "test"},
        {"GATEHOUSE_BASE", nil}
      ],
      stderr_to_stdout: true
    )
  end
end

defmodule Gatehouse.OpenSpec.StatusAgentBornTest do
  # protects: an agent's diff never adds a change born past draft (verification/FR-1009)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Status, Tree}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    config(root, [])
    change(root, "old")
    git_init(root)
    commit(root, "base")
    git(root, ~w(checkout -q -b lane))
    :ok
  end

  defp born(root, status) do
    put(root, "openspec/changes/new/.openspec.yaml", "status: #{status}\n")
    commit(root, "a lane adds a change")
  end

  defp findings(root, actor), do: Status.approval_findings(Tree.load(root), actor, "main")

  for status <- ~w(in-progress approved) do
    test "an agent adding a change born #{status} is refused; a person or the runner passes",
         %{tmp_dir: root} do
      born(root, unquote(status))

      assert [finding] = findings(root, :agent)
      assert finding.file == "openspec/changes/new/.openspec.yaml"
      assert finding.message =~ "new: an agent's diff adds a change born `#{unquote(status)}`"
      assert finding.message =~ "mix gatehouse.openspec.approve"

      assert findings(root, :person) == []
      assert findings(root, :runner) == []
    end
  end

  test "an agent adding a change born draft passes", %{tmp_dir: root} do
    born(root, "draft")
    assert findings(root, :agent) == []
  end

  test "an uncommitted born change is the agent's diff too", %{tmp_dir: root} do
    put(root, "openspec/changes/new/.openspec.yaml", "status: in-progress\n")
    assert [_] = findings(root, :agent)
  end

  test "an agent moving an existing draft to in-progress passes", %{tmp_dir: root} do
    put(root, "openspec/changes/old/.openspec.yaml", "status: in-progress\n")
    commit(root, "a lane starts work")
    assert findings(root, :agent) == []
  end
end
