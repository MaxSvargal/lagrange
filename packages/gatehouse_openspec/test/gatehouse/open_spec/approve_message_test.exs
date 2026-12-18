defmodule Gatehouse.OpenSpec.ApproveMessageTest do
  # protects: verification/FR-1426 a person commit made by approve refuses Cyrillic in its person or trailers before it writes anything
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Approve

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Built from code points so this file holds no Cyrillic.
  @russian <<0x041F::utf8, 0x0440::utf8, 0x0438::utf8, 0x0432::utf8, 0x0435::utf8, 0x0442::utf8>>

  @proposal "## Why\n\nA person names the work to start, and the reason is long enough to read.\n\n## What Changes\n\n- One thing changes.\n"
  @delta """
  ## ADDED Requirements

  ### Requirement: `verification/FR-1008` a thing

  The system SHALL do a thing.

  #### Scenario: it does {#verification/FR-1008/S1}
  - **WHEN** asked
  - **THEN** it does
  """

  defp fixture(root) do
    put(
      root,
      ".gatehouse.exs",
      inspect(extensions: [Gatehouse.OpenSpec], text: [cyrillic: :forbid])
    )

    change(root, "a", %{
      "proposal.md" => @proposal,
      "specs/verification/spec.md" => @delta
    })

    git_init(root)
    commit(root, "fixture")
  end

  defp head(root) do
    {out, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: root)
    out
  end

  @tag scenario: "verification/FR-1426/S7"
  test "a Russian quote in the person is refused, nothing written or committed", %{tmp_dir: root} do
    fixture(root)
    before = head(root)

    assert {:error, reason} =
             Approve.approve(root, ~w(a),
               commit: true,
               actor: :person,
               person: "Ann <ann@example.com> " <> @russian
             )

    assert reason =~ "Person"
    assert reason =~ "line 1"
    refute reason =~ @russian
    assert head(root) == before
    assert File.read!(Path.join(root, "openspec/changes/a/.openspec.yaml")) == "status: draft\n"
  end

  @tag scenario: "verification/FR-1426/S8"
  test "a Russian extra trailer is refused, an English one is committed", %{tmp_dir: root} do
    fixture(root)

    assert {:error, reason} =
             Approve.approve(root, ~w(a),
               commit: true,
               actor: :person,
               person: "Ann <ann@example.com>",
               trailers: [{"Owner-Quote", @russian}]
             )

    assert reason =~ "Owner-Quote"

    assert {:ok, %{approved: ["a"], commit: sha}} =
             Approve.approve(root, ~w(a),
               commit: true,
               actor: :person,
               person: "Ann <ann@example.com>",
               trailers: [{"Owner-Quote", "go ahead (translated)"}]
             )

    assert is_binary(sha)
  end
end
