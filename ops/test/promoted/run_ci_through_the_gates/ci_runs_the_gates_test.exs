defmodule Axonn.Promoted.RunCiThroughTheGates.CiRunsTheGatesTest do
  @moduledoc """
  Promoted out of the archived change run-ci-through-the-gates.

  `deployment/FR-025/S1` -- every job runs a gate developers run.
  `deployment/FR-025/S2` -- GitHub Actions is the only pipeline.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @workflow ".github/workflows/prepush.yml"
  @setup ~w(local.hex local.rebar archive.install deps.get assets.setup)
  @mix ~r/(?:^|[\s;(&|])mix\s+([\w.]+)/

  defp jobs do
    doc = YamlElixir.read_from_file!(Path.join(@root, @workflow))

    for {name, job} <- doc["jobs"] do
      {name, for(%{"run" => run} <- job["steps"], do: String.trim(run))}
    end
  end

  defp gate_commands do
    for {_gate, _kind, command} <- Ops.Gates.tables(), do: String.trim(command, "`")
  end

  @tag scenario: "deployment/FR-025/S1"
  test "every job runs a gate and otherwise only sets up" do
    gates = gate_commands()
    jobs = jobs()

    assert List.keymember?(jobs, "prepush", 0)

    for {job, commands} <- jobs do
      assert Enum.any?(commands, &(&1 in gates)), "#{job} runs no gate"

      for command <- commands, command not in gates, [_, task] <- Regex.scan(@mix, command) do
        assert task in @setup, "#{job} runs `mix #{task}`, which is neither a gate nor setup"
      end
    end
  end

  @tag scenario: "deployment/FR-025/S2"
  test "GitHub Actions is the only pipeline" do
    assert Path.wildcard(Path.join(@root, ".github/workflows/*")) == [Path.join(@root, @workflow)]

    for gone <- [".gitlab-ci.yml", "ci", "ops/ci/successors.yml"],
        do: refute(File.exists?(Path.join(@root, gone)))
  end
end
