defmodule Ops.RemoteEnforcementTest do
  use ExUnit.Case, async: true

  @root Path.expand("../..", __DIR__)
  @workflow ".github/workflows/prepush.yml"

  defp workflow, do: YamlElixir.read_from_file!(Path.join(@root, @workflow))

  defp triggers(doc), do: doc["on"] || doc[true]

  defp runs(doc) do
    for {_name, job} <- doc["jobs"], %{"run" => run} <- job["steps"], do: run
  end

  @tag subject: "testing/FR-925/S1"
  test "the workflow runs the push gate by hand and is the only GitHub workflow" do
    doc = workflow()

    assert "mix prepush" in runs(doc)
    assert Map.keys(triggers(doc)) == ["workflow_dispatch"]

    assert Path.wildcard(Path.join(@root, ".github/workflows/*")) == [Path.join(@root, @workflow)]
  end
end
