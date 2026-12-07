defmodule Gatehouse.ReadonlyApprovalCommitTest do
  @moduledoc "An approval commit opens its contract (`verification/FR-9128`)."
  # protects: verification/FR-9128
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Readonly

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @config ~s([readonly: ["openspec/changes/*/contract.yaml"], persons: ["ana@example.com"]]\n)
  @contract "openspec/changes/x/contract.yaml"
  @meta "openspec/changes/x/.openspec.yaml"
  @author ["-c", "user.name=Ana", "-c", "user.email=ana@example.com"]

  defp meta(status), do: "schema: lagrange\nstatus: #{status}\nlevel: platform\n"

  defp approve!(dir, person) do
    put!(dir, @meta, meta("approved"))
    put!(dir, @contract, "scenarios: [a]\n")
    git!(dir, ["add", "-A"])

    message =
      "Approve x\n\nApproved-By: person\nApproval-Rule: by-name\nPerson: #{person}\n"

    git!(dir, @author ++ ["commit", "-q", "-m", message])
  end

  setup %{tmp_dir: dir} do
    repo!(dir, %{".gatehouse.exs" => @config, @meta => meta("draft")})
    git!(dir, ["checkout", "-q", "-b", "work"])
    :ok
  end

  @tag scenario: "verification/FR-9128/S1"
  test "verification/FR-9128/S1 a person's approval commit passes", %{tmp_dir: dir} do
    approve!(dir, "Ana <ana@example.com>")

    assert Readonly.run(dir, actor: :agent) == :ok
  end

  @tag scenario: "verification/FR-9128/S2"
  test "verification/FR-9128/S2 a later edit of the approved contract blocks", %{tmp_dir: dir} do
    approve!(dir, "Ana <ana@example.com>")
    put!(dir, @contract, "scenarios: [a, b]\n")
    commit!(dir, "widen x")

    assert {:error, text} = Readonly.run(dir, actor: :agent)
    assert text =~ @contract

    git!(dir, ["reset", "-q", "--hard", "HEAD~1"])
    put!(dir, @contract, "scenarios: []\n")
    assert {:error, _uncommitted} = Readonly.run(dir, actor: :agent)
  end

  @tag scenario: "verification/FR-9128/S3"
  test "verification/FR-9128/S3 a Person who is not the author blocks", %{tmp_dir: dir} do
    approve!(dir, "Bo <bo@example.com>")

    assert {:error, text} = Readonly.run(dir, actor: :agent)
    assert text =~ @contract
  end

  @tag scenario: "verification/FR-9128/S4"
  test "verification/FR-9128/S4 the refusal names the approve task" do
    {:edit, fix} = Gatehouse.Steps.step(:readonly).fix

    assert fix =~ "mix gatehouse.openspec.approve CHANGE --commit"
  end
end
