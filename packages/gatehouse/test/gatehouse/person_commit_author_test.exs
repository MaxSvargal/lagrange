defmodule Gatehouse.PersonCommitAuthorTest do
  @moduledoc "A person commit counts only as its listed author's (`verification/FR-9138`)."
  # protects: verification/FR-9138
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Base

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @meta "openspec/changes/x/.openspec.yaml"

  setup %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => ~s([persons: ["ana@example.com"]]\n),
      "test/a_test.exs" => "a\n",
      @meta => "status: draft\n"
    })

    git!(dir, ["checkout", "-q", "-b", "work"])
    :ok
  end

  defp commit_by!(dir, email, trailers) do
    git!(dir, ["add", "-A"])
    message = Enum.join(["Person commit", "" | trailers], "\n")

    git!(dir, [
      "-c",
      "user.name=Someone",
      "-c",
      "user.email=#{email}",
      "commit",
      "-q",
      "--allow-empty",
      "-m",
      message
    ])
  end

  @instruction [
    "Approved-By: person",
    "Approval-Rule: instruction",
    "Person: Ana <ana@example.com>",
    "Instruction: rewrite ok",
    "Covers: test/**"
  ]

  @tag scenario: "verification/FR-9138/S1"
  test "verification/FR-9138/S1 trailers by another author do not count", %{tmp_dir: dir} do
    put!(dir, "test/a_test.exs", "b\n")
    commit_by!(dir, "agent@example.com", @instruction)

    assert Base.instruction(dir, "main", "test/a_test.exs") == nil

    commit_by!(dir, "ana@example.com", @instruction)

    assert {_sha, "Ana <ana@example.com>", "rewrite ok"} =
             Base.instruction(dir, "main", "test/a_test.exs")
  end

  @tag scenario: "verification/FR-9138/S2"
  test "verification/FR-9138/S2 an unlisted author does not count", %{tmp_dir: dir} do
    by_name = fn person ->
      ["Approved-By: person", "Approval-Rule: by-name", "Person: #{person}"]
    end

    put!(dir, @meta, "status: approved\n")
    commit_by!(dir, "bo@example.com", by_name.("Bo <bo@example.com>"))

    assert Base.person_commit(dir, "main", @meta) == nil

    put!(dir, @meta, "status: approved\nlevel: platform\n")
    commit_by!(dir, "ana@example.com", by_name.("Ana <ana@example.com>"))
    assert {_sha, "Ana <ana@example.com>"} = Base.person_commit(dir, "main", @meta)
  end
end
