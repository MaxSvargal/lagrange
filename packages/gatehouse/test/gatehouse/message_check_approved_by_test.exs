defmodule Gatehouse.MessageCheckApprovedByTest do
  @moduledoc "A hand-written approval trailer is refused (`verification/FR-9140`)."
  # protects: verification/FR-9140
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture, only: [git!: 2]

  alias Gatehouse.MessageCheck

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @hook Path.expand("../../priv/githooks/commit-msg", __DIR__)
  @message "Fix x\n\nApproved-By: person\nPerson: Ana <ana@example.com>\n"
  @tasks [
    "mix gatehouse.openspec.approve CHANGE --commit",
    "mix gatehouse.instruct",
    "mix gatehouse.ceiling.raise"
  ]

  defp hook(dir, env) do
    file = Path.join(dir, "MSG")
    File.write!(file, @message)
    System.cmd("sh", [@hook, file], cd: dir, stderr_to_stdout: true, env: env)
  end

  @tag scenario: "verification/FR-9140/S1"
  test "verification/FR-9140/S1 an agent's commit with the trailer is refused", %{tmp_dir: dir} do
    assert MessageCheck.text(@message) == {:error, [%{line: 3, rule: :approved_by_by_hand}]}

    fix = Gatehouse.Refusal.fix("commit_msg.approved_by_by_hand")
    for task <- @tasks, do: assert(fix =~ task)

    git!(dir, ["init", "-q", "-b", "main"])
    assert {out, 1} = hook(dir, [{"GATEHOUSE_PERSON_TASK", nil}])
    assert out =~ "approved_by_by_hand"
    assert String.trim_trailing(out) |> String.ends_with?(fix)

    assert {_out, 0} = hook(dir, [{"GATEHOUSE_PERSON_TASK", "1"}])
  end
end
