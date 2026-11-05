defmodule Mix.Tasks.Gatehouse.PromptNames do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks that the shipped prompts name only tasks and paths that exist"
  @moduledoc """
  Prints each `mix` task and repository path a shipped prompt names that
  does not exist, and fails when there is one (`platform/FR-213`), through
  `Gatehouse.PromptNames`.

      mix gatehouse.prompt_names
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    Mix.Task.run("loadpaths")

    case Gatehouse.PromptNames.findings(Gatehouse.Config.root()) do
      [] ->
        Mix.shell().info("prompt_names: clean")

      findings ->
        Enum.each(findings, &Mix.shell().info(Gatehouse.Finding.describe(&1)))
        Mix.raise("prompt_names: #{length(findings)} findings")
    end
  end
end
