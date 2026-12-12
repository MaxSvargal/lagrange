defmodule Mix.Tasks.Gatehouse.Step do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs one gate step alone, with a stable exit contract"
  @moduledoc """
  Runs one step of `.gatehouse.exs`'s gates, and the steps it needs first. It
  exits 0 when the step passes or only reports and 1 when it blocks; this is
  what ex_check, lefthook and pre-commit call (`priv/runners/`).

      mix gatehouse.step format
      mix gatehouse.step complexity --format json   # one JSON object on stdout
      mix gatehouse.step doc_links --all            # every doc, as a whole run reads it
      mix gatehouse.step affected --files test/a_test.exs,test/b_test.exs   # a suites step over these files only
      mix gatehouse.step readonly,test_integrity    # both in one VM; 1 when any blocks

  The JSON is `{"step", "status", "findings"}`: `status` is `passed`,
  `reported` or `blocked`, and each finding has `rule`, `file`, `line`,
  `message`, `fix` and `blocks`. Everything else the step prints goes to stderr.

  It runs in the environment the project's `cli/0` prefers for `precommit`,
  so a step answers alone as it does inside the gate.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _args, _invalid} = OptionParser.parse(argv, strict: [format: :string, all: :boolean])

    Gatehouse.Gates.in_gate_env(
      "gatehouse.step",
      argv,
      fn ->
        Gatehouse.Budget.export_child_env()

        case Gatehouse.StepRun.main(argv) do
          0 -> :ok
          status -> exit({:shutdown, status})
        end
      end,
      result_line: opts[:format] == "json"
    )
  end
end
