defmodule Mix.Tasks.Gatehouse.InstructTest do
  @moduledoc "The instruct task records a person's word as a commit the gates read (`verification/FR-9135`)."
  # protects: verification/FR-9135
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.{Base, Instruct}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => ~s([persons: ["ana@example.com"]]\n),
      "test/a_test.exs" => "a\n"
    })

    git!(dir, ["config", "user.name", "Ana"])
    git!(dir, ["config", "user.email", "ana@example.com"])
    git!(dir, ["checkout", "-q", "-b", "work"])
    :ok
  end

  defp head(dir), do: dir |> git!(["rev-parse", "HEAD"]) |> String.trim()

  @tag scenario: "verification/FR-9135/S1"
  test "verification/FR-9135/S1 the commit is read as an instruction", %{tmp_dir: dir} do
    put!(dir, "test/a_test.exs", "b\n")
    git!(dir, ["add", "test/a_test.exs"])

    assert {:ok, sha} = Instruct.record(dir, "move it", ["test/a_test.exs"], actor: :person)

    assert {^sha, "Ana <ana@example.com>", "move it"} =
             Base.instruction(dir, "main", "test/a_test.exs")

    assert git!(dir, ["show", "--name-only", "--format=", sha]) =~ "test/a_test.exs"
  end

  @tag scenario: "verification/FR-9135/S2"
  test "verification/FR-9135/S2 an agent actor is refused", %{tmp_dir: dir} do
    before = head(dir)

    assert {:error, text} = Instruct.record(dir, "move it", ["test/a_test.exs"], actor: :agent)
    assert text =~ ":agent"
    assert {:error, _} = Instruct.record(dir, "move it", ["test/a_test.exs"], actor: :runner)
    assert head(dir) == before
  end

  @tag scenario: "verification/FR-9135/S3"
  test "verification/FR-9135/S3 empty words or an unlisted author are refused", %{tmp_dir: dir} do
    before = head(dir)

    assert {:error, text} = Instruct.record(dir, " ", ["test/a_test.exs"], actor: :person)
    assert text =~ "--words"

    assert {:error, text} =
             Instruct.record(dir, "move it", ["test/a_test.exs"],
               actor: :person,
               person: "Bo <bo@example.com>"
             )

    assert text =~ "persons:"
    assert head(dir) == before
  end

  @tag scenario: "verification/FR-9137/S1"
  test "verification/FR-9137/S1 a staged path outside the covers is refused", %{tmp_dir: dir} do
    before = head(dir)
    put!(dir, "test/a_test.exs", "b\n")
    put!(dir, "openspec/changes/x/contract.yaml", "apps: []\n")
    git!(dir, ["add", "test/a_test.exs", "openspec/changes/x/contract.yaml"])

    assert {:error, text} = Instruct.record(dir, "rewrite ok", ["test/**"], actor: :person)
    assert text =~ "openspec/changes/x/contract.yaml"
    refute text =~ "test/a_test.exs"
    assert head(dir) == before
  end

  @tag scenario: "verification/FR-9137/S2"
  test "verification/FR-9137/S2 covers over an approval path are refused", %{tmp_dir: dir} do
    before = head(dir)

    for covers <- [
          ["openspec/**"],
          ["openspec/changes/foo/*.yaml"],
          ["openspec/specs/verification/spec.md"]
        ] do
      assert {:error, text} = Instruct.record(dir, "ok", covers, actor: :person)
      assert text =~ "mix gatehouse.openspec.approve CHANGE --commit"
    end

    assert head(dir) == before
  end
end
