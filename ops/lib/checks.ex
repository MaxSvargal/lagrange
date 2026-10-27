defmodule Ops.Checks do
  @moduledoc "Axonn's own checks as `Gatehouse.Check` modules (D7)."

  @doc "`rows` of `%{file:, line:, detail:}` as findings of `rule`, files relative to `root`."
  def findings(rows, rule, root) do
    for row <- rows do
      %Gatehouse.Finding{
        rule: rule,
        file: row.file && Path.relative_to(row.file, root),
        line: row[:line],
        message: row.detail
      }
    end
  end
end

defmodule Ops.GateAnswers.Check do
  @moduledoc "Literal answers no gate declares, and raw `Gates.decide` calls (`testing/FR-034`)."
  @behaviour Gatehouse.Check

  @compile {:no_warn_undefined, Lagrange.Engine.GateAnswers}

  alias Lagrange.Engine.GateAnswers

  @impl true
  def findings(root) do
    projects = Gatehouse.Config.section(:boundary, root)[:roots]
    files = root |> GateAnswers.test_files(projects) |> Enum.filter(&File.exists?/1)
    answers = GateAnswers.findings(files, index: GateAnswers.index_root(root, projects))

    raw =
      for call <- GateAnswers.decide_calls(root, projects),
          not GateAnswers.decide_allowed?(call.file),
          do:
            Map.put(
              %{call | file: Path.join(root, call.file)},
              :detail,
              "calls Gates.decide; answer through the kit's answer/2,3"
            )

    Ops.Checks.findings(answers ++ raw, "gate_answers", root)
  end
end

defmodule Ops.TestPutEnv.Check do
  @moduledoc "Tests that set the whole run's environment (`testing/FR-039`, `testing/FR-049`)."
  @behaviour Gatehouse.Check

  @impl true
  def findings(root) do
    root
    |> Ops.TestPutEnv.test_files()
    |> Ops.TestPutEnv.findings()
    |> Ops.Checks.findings("test_put_env", root)
  end
end

defmodule Ops.JourneyActs.Check do
  @moduledoc "Journeys whose acts miss a browser or a registered hook (`verification/FR-062`)."
  @behaviour Gatehouse.Check

  @impl true
  def findings(root) do
    []
    |> Ops.JourneyActs.findings()
    |> Ops.Checks.findings("journey_acts", root)
  end
end
