defmodule Gatehouse.ReadonlyDraftContractTest do
  @moduledoc """
  A draft's `contract.yaml` is the agent's to write; an approved or
  archived change's is not (`verification/FR-1342`).
  """
  # protects: verification/FR-1342
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Readonly

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @config ~s([readonly: ["openspec/changes/*/contract.yaml"]]\n)
  @contract "openspec/changes/x/contract.yaml"
  @meta "openspec/changes/x/.openspec.yaml"

  defp meta(status), do: "schema: lagrange\nstatus: #{status}\nlevel: platform\n"

  @tag scenario: "verification/FR-1342/S1"
  test "verification/FR-1342/S1 a new draft writes its contract", %{tmp_dir: dir} do
    repo!(dir, %{".gatehouse.exs" => @config})
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, @meta, meta("draft"))
    put!(dir, @contract, "scenarios: []\n")

    assert Readonly.run(dir, actor: :agent) == :ok
    assert Readonly.draft_contract?(dir, "main", @contract)

    commit!(dir, "draft x")
    put!(dir, @contract, "scenarios: [a]\n")
    assert Readonly.run(dir, actor: :agent) == :ok
  end

  test "a quoted status with a comment reads as a draft", %{tmp_dir: dir} do
    repo!(dir, %{".gatehouse.exs" => @config})
    put!(dir, @meta, "schema: lagrange\nstatus: \"draft\"  # not yet approved\n")

    assert Readonly.draft_contract?(dir, "main", @contract)
  end

  describe "a base that holds x approved" do
    setup %{tmp_dir: dir} do
      repo!(dir, %{
        ".gatehouse.exs" => @config,
        @meta => meta("approved"),
        @contract => "scenarios: []\n"
      })

      git!(dir, ["checkout", "-q", "-b", "work"])
      :ok
    end

    @tag scenario: "verification/FR-1342/S2"
    test "verification/FR-1342/S2 an approved change's contract blocks", %{tmp_dir: dir} do
      put!(dir, @contract, "scenarios: [a]\n")

      assert {:error, text} = Readonly.run(dir, actor: :agent)

      assert text =~
               ~s(#{@contract}: modified against main, and `readonly:` holds "openspec/changes/*/contract.yaml")

      refute Readonly.draft_contract?(dir, "main", @contract)
    end

    @tag scenario: "verification/FR-1342/S3"
    test "verification/FR-1342/S3 a status moved back to draft blocks", %{tmp_dir: dir} do
      put!(dir, @meta, meta("draft"))
      put!(dir, @contract, "scenarios: [a]\n")

      assert {:error, text} = Readonly.run(dir, actor: :agent)
      assert text =~ "#{@contract}: modified against main"
      refute Readonly.draft_contract?(dir, "main", @contract)
    end

    test "an in-progress change's deleted contract blocks", %{tmp_dir: dir} do
      put!(dir, @meta, meta("in-progress"))
      File.rm!(Path.join(dir, @contract))
      commit!(dir, "work")

      assert {:error, text} = Readonly.run(dir, actor: :agent)
      assert text =~ "#{@contract}: deleted against main"
    end
  end

  @tag scenario: "verification/FR-1342/S5"
  test "verification/FR-1342/S5 an archived change's contract blocks", %{tmp_dir: dir} do
    repo!(dir, %{".gatehouse.exs" => ~s([readonly: ["openspec/changes/**/contract.yaml"]]\n)})
    git!(dir, ["checkout", "-q", "-b", "work"])
    archived = "openspec/changes/archive/x/contract.yaml"
    put!(dir, "openspec/changes/archive/x/.openspec.yaml", meta("draft"))
    put!(dir, archived, "scenarios: []\n")

    assert {:error, text} = Readonly.run(dir, actor: :agent)
    assert text =~ "#{archived}: added against main"
    refute Readonly.draft_contract?(dir, "main", archived)
  end

  test "other files of a draft and a contract elsewhere stay read-only", %{tmp_dir: dir} do
    repo!(dir, %{".gatehouse.exs" => @config})
    put!(dir, @meta, meta("draft"))

    refute Readonly.draft_contract?(dir, "main", "openspec/changes/x/proposal.md")
    refute Readonly.draft_contract?(dir, "main", "openspec/changes/x/specs/contract.yaml")
    refute Readonly.draft_contract?(dir, "main", "openspec/changes/y/contract.yaml")
  end
end
