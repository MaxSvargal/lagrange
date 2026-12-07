defmodule Mix.Tasks.Gatehouse.RuleChecks do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks that each rule line names the check that enforces it"
  @moduledoc """
  Checks that each rule line of the usage rules, skills and agent rules
  names a check that exists or a reason, and that a file's lines with
  neither stay under its row (`verification/FR-1253`,
  `Gatehouse.RuleChecks`).

      mix gatehouse.rule_checks
      mix gatehouse.rule_checks --write   # lower the rows to today's counts
  """
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    root = Gatehouse.Config.root()
    if "--write" in args, do: Gatehouse.RuleChecks.write(root)

    case Gatehouse.Gates.run_check(Gatehouse.RuleChecks, root) do
      {:ok, text} -> Mix.shell().info("rule_checks: clean" <> text)
      {_red, text} -> Mix.raise("rule_checks:\n" <> text)
    end
  end
end
