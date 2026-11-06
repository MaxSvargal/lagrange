defmodule Mix.Tasks.Lagrange.Engine.Lint.Tautology do
  use Boundary, classify_to: Lagrange.Engine
  @shortdoc "Refuses an ensures or expect computed by the action it checks"

  @moduledoc """
  Reads each app's `lib/**/*.ex` and `test/**/*_examples_test.exs` and
  refuses an `ensures` check that runs its own action and an example
  `expect` its subject action computes (`verification/FR-006`,
  `verification/FR-1075`). Runs with `MIX_ENV=test`.

      mix lagrange.engine.lint.tautology
  """
  use Mix.Task

  @compile {:no_warn_undefined, Lagrange.Examples.Tautology}

  @impl Mix.Task
  def run(_args) do
    unless Code.ensure_loaded?(Lagrange.Examples.Tautology),
      do: Mix.raise("lagrange.engine.lint.tautology runs with MIX_ENV=test")

    apps = Mix.Project.apps_paths() || %{Mix.Project.config()[:app] => "."}

    findings =
      apps
      |> Enum.flat_map(fn {_app, path} ->
        Enum.flat_map(
          ["lib/**/*.ex", "test/**/*_examples_test.exs"],
          &Path.wildcard(under(path, &1))
        )
      end)
      |> Enum.sort()
      |> Enum.map(&{&1, File.read!(&1)})
      |> Lagrange.Examples.Tautology.findings()

    case findings do
      [] -> Mix.shell().info("lint.tautology: no ensures or expect runs its own action")
      findings -> Mix.raise(message(findings))
    end
  end

  defp under(".", glob), do: glob
  defp under(path, glob), do: Path.join(path, glob)

  defp describe(%{kind: :ensures} = finding) do
    "  #{finding.file}:#{finding.line}: ensures #{finding.check} of #{finding.subject} runs it: " <>
      finding.call
  end

  defp describe(%{kind: :expect} = finding) do
    "  #{finding.file}:#{finding.line}: expect of #{finding.example} runs its subject: " <>
      finding.call
  end

  @doc false
  @spec message([map()]) :: String.t()
  def message(findings) do
    "lint.tautology:\n" <>
      Enum.map_join(findings, "\n", &describe/1) <>
      "\nFix: at each file:line above, compute the expected value without calling the action " <>
      "it checks: from the inputs, a fixture or a literal"
  end
end
