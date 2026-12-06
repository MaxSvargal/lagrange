defmodule Axonn.Promoted.RunCiThroughTheGates.CiRunsTheGatesTest do
  @moduledoc """
  Promoted out of the archived change run-ci-through-the-gates.

  `deployment/FR-025/S1` -- every checking job runs a gate developers run.
  `deployment/FR-025/S2` -- GitLab is the only pipeline.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @reserved ~w(stages workflow default variables include image services cache before_script after_script)
  @setup ~w(local.hex local.rebar archive.install deps.get assets.setup)
  @mix ~r/(?:^|[\s;(&|])mix\s+([\w.]+)/

  defp pipeline do
    doc = read(".gitlab-ci.yml")

    for %{"local" => file} <- List.wrap(doc["include"]), reduce: doc do
      acc -> Map.merge(read(String.trim_leading(file, "/")), acc)
    end
  end

  defp read(file), do: Ops.CiYaml.read!(Path.join(@root, file))

  defp job(doc, name) do
    definition = Map.fetch!(doc, name)

    definition
    |> Map.get("extends", [])
    |> List.wrap()
    |> Enum.map(&job(doc, &1))
    |> Enum.reduce(%{}, &Map.merge(&2, &1))
    |> Map.merge(Map.delete(definition, "extends"))
  end

  defp commands(doc, name) do
    job = job(doc, name)
    before = Map.get(job, "before_script", get_in(doc, ["default", "before_script"]) || [])
    Enum.map(Ops.CiYaml.expand(before, doc) ++ Map.get(job, "script", []), &to_string/1)
  end

  defp gate_commands do
    for {_gate, _kind, command} <- Ops.Gates.tables(), do: String.trim(command, "`")
  end

  @tag scenario: "deployment/FR-025/S1"
  test "every checking job runs a gate and otherwise only sets up" do
    doc = pipeline()
    gates = gate_commands()

    jobs =
      for job <- Map.keys(doc),
          not String.starts_with?(job, "."),
          job not in @reserved,
          job(doc, job)["stage"] == "gate",
          job != "conformance",
          do: job

    assert "prepush" in jobs

    for job <- jobs do
      commands = commands(doc, job)
      assert Enum.any?(commands, &(&1 in gates)), "#{job} runs no gate"

      for command <- commands, command not in gates, [_, task] <- Regex.scan(@mix, command) do
        assert task in @setup, "#{job} runs `mix #{task}`, which is neither a gate nor setup"
      end
    end
  end

  @tag scenario: "deployment/FR-025/S2"
  test "GitLab is the only pipeline" do
    refute File.exists?(Path.join(@root, ".github/workflows"))
    refute File.exists?(Path.join(@root, "ops/ci/successors.yml"))
  end
end
