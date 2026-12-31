defmodule Mix.Tasks.Gatehouse.Openspec.Status do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Fails when a change's status is missing, unknown or contradicts its tasks"
  @moduledoc """
  Fails when a change's `status:` is missing, outside the configured
  vocabulary, or `draft` with a task ticked, when a task carries an empty
  `{operator: }`, or when `GATEHOUSE_ACTOR=agent` and the diff against the
  base sets a change to `approved`. A `depends_on` edge the change neither
  cites nor names in its proposal is printed as a warning, and `--fix`
  drops it (`verification/FR-1294`). A diff whose added `depends_on` edges take
  the waiting share or the longest chain above its ceiling is a warning, and
  a failure under `GATEHOUSE_ACTOR=agent` (`verification/FR-1295`). So is a module a
  change uses that another open contract adds, unreached through `depends_on`;
  `--fix` adds the adder unless it closes a cycle (`verification/FR-1022`).

      mix gatehouse.openspec.status
      mix gatehouse.openspec.status --fix      # applies the renames, draft -> in-progress, drops unbacked edges, adds inferred ones
      mix gatehouse.openspec.status --list     # every offender, with its reason
      mix gatehouse.openspec.status --waiting  # open work, then the tasks waiting on the operator

  `--fix` never fills in a missing status.
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{DependencyMet, InferredDependencies, Status, Tree}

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
    tree = if opts[:fix], do: drop_unbacked(root, settings), else: tree
    tree = if opts[:fix], do: add_inferred(root, tree, settings), else: tree

    for edge <- DependencyMet.unbacked(tree, settings),
        do: Mix.shell().info("warning: " <> Status.unbacked_message(edge))

    actor = Gatehouse.Actor.current()
    base = Gatehouse.Base.ref(root)

    findings =
      Status.marker_findings(tree) ++
        Status.approval_findings(tree, actor, base) ++
        warn(Status.chain_findings(tree, actor, base)) ++
        warn(InferredDependencies.findings(tree, settings, actor))

    lines =
      Enum.map(offenders, &"  #{&1.file}  #{Status.reason(&1, settings)}") ++
        Enum.map(findings, &"  #{&1.file}  #{&1.message}")

    fixes = Enum.map(offenders, &fix_key(&1.verdict)) ++ Enum.map(findings, &fix_key(&1.rule))

    if opts[:list], do: Enum.each(lines, &Mix.shell().info(&1))
    if opts[:waiting], do: print_waiting(Status.waiting(tree))

    case lines do
      [] ->
        Mix.shell().info("openspec status: #{length(rows)} changes, all stated")

      _ ->
        Gatehouse.Friction.record(root, "status", Enum.map(fixes, &Gatehouse.Refusal.friction/1))

        Mix.raise("""
        #{length(lines)} findings over #{length(rows)} changes' status and operator markers:
        #{Enum.join(lines, "\n")}
        #{Gatehouse.Refusal.lines(fixes)}
        """)
    end
  end

  # verification/FR-1294: drops the unbacked edges and reads the tree again.
  defp drop_unbacked(root, settings) do
    for {change, dep} <- Status.drop_unbacked(root, Tree.load(root, settings), settings),
        do: Mix.shell().info("dropped #{change} -> #{dep}")

    Tree.load(root, settings)
  end

  # verification/FR-1022: adds the inferred dependencies and reads the tree again.
  defp add_inferred(root, tree, settings) do
    %{added: added, refused: refused} = InferredDependencies.fix(root, tree, settings)
    for {change, dep} <- added, do: Mix.shell().info("added #{change} -> #{dep}")

    for row <- refused,
        do:
          Mix.shell().info(
            "not added #{row.change} -> #{row.adder}: it would close a dependency cycle"
          )

    Tree.load(root, settings)
  end

  defp warn(findings) do
    {warnings, blocking} = Enum.split_with(findings, & &1.advisory)
    for finding <- warnings, do: Mix.shell().info("warning: " <> finding.message)
    blocking
  end

  @doc false
  # verification/FR-1102: the `Gatehouse.Refusal` key of each verdict and rule.
  @spec fix_key(atom() | {:unreadable, String.t()} | String.t()) :: String.t()
  def fix_key(:missing), do: "status.missing"
  def fix_key({:unreadable, _why}), do: "status.unreadable"
  def fix_key(:off_vocabulary), do: "status.renamed"
  def fix_key(:unknown), do: "status.unknown"
  def fix_key(:draft_with_work), do: "status.draft_with_work"
  def fix_key("operator marker"), do: "status.operator_marker"
  def fix_key("change metadata"), do: "status.metadata"
  def fix_key("change status"), do: "status.agent_approval"
  def fix_key("dependency chains"), do: "status.chain_ceiling"
  def fix_key("inferred dependency"), do: "status.inferred_dependency"
  def fix_key(_kind), do: "status.other"

  defp print_waiting(rows) do
    Mix.shell().info("open work:")

    for %{id: id, open: open, deferred: later} <- rows, open > 0 or later > 0 do
      Mix.shell().info(
        "  #{id}: #{open} open" <> if(later > 0, do: ", #{later} deferred", else: "")
      )
    end

    Mix.shell().info("operator-waiting:")

    for %{id: id, operator: [_ | _] = tasks} <- rows do
      Mix.shell().info("  #{id}:")
      for %{task: task, what: what} <- tasks, do: Mix.shell().info("    #{task} -- #{what}")
    end
  end
end
