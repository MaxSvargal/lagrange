defmodule Mix.Tasks.Gatehouse.Openspec.Status do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Fails when a change's status is missing, unknown or contradicts its tasks"
  @moduledoc """
  Fails when a change's `status:` is missing, outside the configured
  vocabulary, or `draft` with a task ticked, when a task carries an empty
  `{operator: }`, or when `GATEHOUSE_ACTOR=agent` and the diff against the
  base sets a change to `approved`.

      mix gatehouse.openspec.status
      mix gatehouse.openspec.status --fix      # applies the configured renames and draft -> in-progress
      mix gatehouse.openspec.status --list     # every offender, with its reason
      mix gatehouse.openspec.status --waiting  # open work, then the tasks waiting on the operator

  `--fix` never fills in a missing status.
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{Status, Tree}

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} =
      OptionParser.parse(argv, strict: [fix: :boolean, list: :boolean, waiting: :boolean])

    root = Gatehouse.Config.root()
    settings = Gatehouse.OpenSpec.settings(root)
    tree = Tree.load(root, settings)
    rows = Status.rows(tree, settings)
    offenders = Enum.reject(rows, &(&1.verdict == :ok))
    offenders = if opts[:fix], do: Status.fix(root, offenders, settings), else: offenders

    findings =
      Status.marker_findings(tree) ++
        Status.approval_findings(tree, Gatehouse.Actor.current(), Gatehouse.Base.ref(root))

    lines =
      Enum.map(offenders, &"  #{&1.file}  #{Status.reason(&1, settings)}") ++
        Enum.map(findings, &"  #{&1.file}  #{&1.message}")

    if opts[:list], do: Enum.each(lines, &Mix.shell().info(&1))
    if opts[:waiting], do: print_waiting(Status.waiting(tree))

    case lines do
      [] ->
        Mix.shell().info("openspec status: #{length(rows)} changes, all stated")

      _ ->
        Gatehouse.Friction.record(root, "status", friction(offenders, findings))

        Mix.raise("""
        #{length(lines)} findings over #{length(rows)} changes' status and operator markers:
        #{Enum.join(lines, "\n")}
        Fix: `mix gatehouse.openspec.status --fix` rewrites the mechanical ones; set the rest by hand, one of #{Enum.join(settings[:statuses], " | ")}; give each empty `{operator: }` its text
        """)
    end
  end

  # One friction row per kind of finding (`verification/FR-1106`): the
  # refusing function and the verdict or rule, never the finding's text.
  defp friction(offenders, findings) do
    Enum.map(offenders, fn %{verdict: verdict} ->
      {"Gatehouse.OpenSpec.Status.rows:#{verdict_name(verdict)}",
       "run `mix gatehouse.openspec.status --fix`; set the rest by hand"}
    end) ++
      Enum.map(findings, fn
        %{rule: "operator marker"} ->
          {"Gatehouse.OpenSpec.Status.marker_findings", "give each empty `{operator: }` its text"}

        %{rule: _} ->
          {"Gatehouse.OpenSpec.Status.approval_findings",
           "set the status back; a person or the orchestrator approves"}
      end)
  end

  defp verdict_name({verdict, _why}), do: verdict
  defp verdict_name(verdict), do: verdict

  defp print_waiting(rows) do
    Mix.shell().info("open work:")
    for %{id: id, open: open} <- rows, open > 0, do: Mix.shell().info("  #{id}: #{open} open")

    Mix.shell().info("operator-waiting:")

    for %{id: id, operator: [_ | _] = tasks} <- rows do
      Mix.shell().info("  #{id}:")
      for %{task: task, what: what} <- tasks, do: Mix.shell().info("    #{task} -- #{what}")
    end
  end
end
