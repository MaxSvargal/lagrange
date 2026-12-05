defmodule Mix.Tasks.Gatehouse.DslRules do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks or writes the DSL part of the packages' usage rules"
  @moduledoc """
  Checks that the part of each `usage-rules.md` written from its package's
  Spark extensions is current (`verification/FR-1250`,
  `Gatehouse.DslRules`).

      mix gatehouse.dsl_rules
      mix gatehouse.dsl_rules --write
  """
  use Mix.Task

  alias Gatehouse.DslRules

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("compile")
    root = Gatehouse.Config.root()

    if "--write" in args do
      for rel <- DslRules.write(root, DslRules.packages(root)),
          do: Mix.shell().info("dsl_rules: wrote #{rel}")

      :ok
    else
      Gatehouse.Gates.check!(DslRules, root)
    end
  end
end
