defmodule Gatehouse.ReadonlyPersonRuleTest do
  @moduledoc "A person commit opens only what its rule names (`verification/FR-9139`)."
  # protects: verification/FR-9139
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Readonly

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @config ~s([readonly: ["ops/**/*.ceiling", "openspec/changes/*/contract.yaml"], ) <>
            ~s(persons: ["ana@example.com"]]\n)
  @author ["-c", "user.name=Ana", "-c", "user.email=ana@example.com"]

  setup %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => @config,
      "ops/x.ceiling" => "1\n",
      "test/a_test.exs" => "a\n",
      "openspec/changes/x/proposed/contract.yaml" => "scenarios: [a]\n"
    })

    git!(dir, ["checkout", "-q", "-b", "work"])
    :ok
  end

  defp commit_as_ana!(dir, subject, trailers) do
    git!(dir, ["add", "-A"])
    message = Enum.join([subject, "" | trailers], "\n")
    git!(dir, @author ++ ["commit", "-q", "-m", message])
  end

  @tag scenario: "verification/FR-9139/S1"
  test "verification/FR-9139/S1 an instruction does not open what it does not cover", %{
    tmp_dir: dir
  } do
    put!(dir, "test/a_test.exs", "b\n")
    put!(dir, "ops/x.ceiling", "9\n")

    commit_as_ana!(dir, "Rewrite a test", [
      "Approved-By: person",
      "Approval-Rule: instruction",
      "Person: Ana <ana@example.com>",
      "Instruction: rewrite ok",
      "Covers: test/**"
    ])

    assert {:error, text} = Readonly.run(dir, actor: :agent)
    assert text =~ "ops/x.ceiling"
  end

  @tag scenario: "verification/FR-9139/S2"
  test "verification/FR-9139/S2 an approval opens its own change", %{tmp_dir: dir} do
    git!(dir, [
      "mv",
      "openspec/changes/x/proposed/contract.yaml",
      "openspec/changes/x/contract.yaml"
    ])

    commit_as_ana!(dir, "Approve x", [
      "Approved-By: person",
      "Approval-Rule: by-name",
      "Person: Ana <ana@example.com>"
    ])

    assert Readonly.run(dir, actor: :agent) == :ok
  end
end
