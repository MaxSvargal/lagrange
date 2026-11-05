# guards: the generated AGENTS.md explains every check the probe and the wiring check report
defmodule Mix.Tasks.LagrangeGen.AgentsMdChecksTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  # Every check name the probe and the wiring check can report, read from
  # their source: each literal `"check" => "name"` and each name `other/2`
  # answers for another person's rows.
  defp reported_checks do
    lib = Path.join(Mix.Project.deps_paths()[:lagrange_app], "lib/lagrange_app")

    for file <- [Path.join(lib, "probe.ex"), Path.join(lib, "wiring.ex")],
        source = File.read!(file),
        [_, name] <-
          Regex.scan(~r/"check" => "(\w+)"/, source) ++
            Regex.scan(~r/\{"(other_\w+)", "another /, source),
        uniq: true,
        do: name
  end

  defp agents_md do
    test_project()
    |> Igniter.compose_task("lagrange_gen.install", [])
    |> Map.fetch!(:rewrite)
    |> Rewrite.source!("AGENTS.md")
    |> Rewrite.Source.get(:content)
  end

  @tag subject: "Mix.Tasks.LagrangeGen.Install/agents-md-names-every-reported-check"
  test "AGENTS.md explains every check a finding can name" do
    checks = reported_checks()
    agents = agents_md()

    assert length(checks) >= 15, "the source scan found too few checks: #{inspect(checks)}"
    assert Enum.reject(checks, &(agents =~ ~r/^- [^\n]*`#{&1}`/m)) == []
    refute agents =~ "The proof"
  end
end
