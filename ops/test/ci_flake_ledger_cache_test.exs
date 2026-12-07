defmodule Ops.CiFlakeLedgerCacheTest do
  @moduledoc "`testing/FR-915`: the prepush job carries the flake ledger between pipelines."
  # protects: the prepush job keeps the toolchain cache and adds the ledger's own
  use ExUnit.Case, async: true

  @root Path.expand("../..", __DIR__)

  defp read(file), do: Ops.CiYaml.read!(Path.join(@root, file))

  defp prepush do
    gate = read("ci/gate.gitlab-ci.yml")
    jobs = Map.merge(gate, read(".gitlab-ci.yml"))
    merged(jobs, "prepush")
  end

  defp merged(jobs, name) do
    definition = Map.fetch!(jobs, name)

    definition
    |> Map.get("extends", [])
    |> List.wrap()
    |> Enum.map(&merged(jobs, &1))
    |> Enum.reduce(%{}, &Map.merge(&2, &1))
    |> Map.merge(Map.delete(definition, "extends"))
  end

  test "prepush caches the toolchain and the flake ledger" do
    job = prepush()

    assert [%{"reference" => [".lagrange_toolchain", "cache"]}, flakes] = job["cache"]
    assert flakes["key"] == "gatehouse-flakes"
    assert flakes["paths"] == ["gatehouse-flakes.tsv"]
    assert flakes["policy"] == "pull-push"
    assert flakes["when"] == "always"
  end

  test "prepush restores the ledger before the gate and saves it after, best effort" do
    job = prepush()

    assert [%{"reference" => [".lagrange_toolchain", "before_script"]}, restore] =
             job["before_script"]

    assert restore =~ "gatehouse/flakes.tsv"
    assert restore =~ "gatehouse-flakes.tsv"
    assert String.ends_with?(restore, "|| true")

    assert [%{"reference" => [".lagrange_catches", "after_script"]}, save] = job["after_script"]
    assert save =~ "gatehouse-flakes.tsv"
    assert String.ends_with?(save, "|| true")
  end
end
