defmodule Gatehouse.OpenSpec.GraphCheck do
  @moduledoc """
  One change read against the living specs and every open change at the
  current base (`verification/FR-1343`), as one list of findings with a
  `kind`, the `ids` and `changes` named, `blocking`, a `message` and, for a
  stale delta, the landing `commit`. Kinds: `overlap` (another open change
  edits the same requirement with no `depends_on` between them, the
  checkout's half of `verification/FR-1137`), `stale_delta`
  (`Gatehouse.OpenSpec.GraphCheck.StaleDelta`), `dangling` (a cited id or
  `path:line` nothing holds), `dependency` (a missing change, a cycle, an
  unbacked edge or a chain over its ceiling), `guard`, `generic` and
  `product` (`Gatehouse.OpenSpec.GraphPlacement`), and `check_failed`.
  Reads only.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{
    ArchiveIndex,
    Chains,
    Citations,
    DependencyMet,
    GraphPlacement,
    Guards,
    Ids,
    Metadata,
    Roadmap,
    ScenarioLinks,
    Tree
  }

  alias Gatehouse.OpenSpec.GraphCheck.StaleDelta

  @type finding :: %{
          kind: String.t(),
          ids: [String.t()],
          changes: [String.t()],
          blocking: boolean(),
          message: String.t(),
          commit: String.t() | nil
        }
  @type report :: %{change: String.t(), base: String.t() | nil, findings: [finding()]}

  @cited ~r/(?<![A-Za-z0-9_\/.-])([a-z][a-z0-9-]*\/FR-[0-9]+)(?![0-9])/
  @renamed ~r/^-\s+(FROM|TO):\s+`\#\#\#\s+Requirement:\s+(.+)`\s*$/m

  @doc "The report of change `id` under `root`, or `{:error, reason}` when it is not open."
  @spec run(Path.t(), String.t(), keyword()) :: {:ok, report()} | {:error, String.t()}
  def run(root, id, _opts \\ []) do
    settings = Gatehouse.OpenSpec.settings(root)
    tree = Tree.load(root, settings)

    case Enum.find(tree.changes, &(&1.id == id)) do
      nil ->
        {:error, "no open change named #{id} under #{Tree.changes_dir(settings[:root])}"}

      change ->
        ctx = context(root, tree, settings, change)

        findings =
          [
            overlap: &overlaps/1,
            stale_delta: &StaleDelta.findings/1,
            dangling: &dangling/1,
            dependency: &dependencies/1,
            guard: &guards/1,
            placement: &placement/1
          ]
          |> Enum.flat_map(fn {name, check} -> guarded(name, fn -> check.(ctx) end) end)

        {:ok, %{change: id, base: ctx.base, findings: findings}}
    end
  end

  @doc "Whether any finding of `report` blocks."
  @spec blocking?(report()) :: boolean()
  def blocking?(report), do: Enum.any?(report.findings, & &1.blocking)

  @doc "`report` as text, one line per finding and a closing line."
  @spec render(report()) :: String.t()
  def render(report) do
    lines =
      for f <- report.findings do
        names = Enum.join(f.ids ++ f.changes, ", ")
        "#{f.kind} (#{if f.blocking, do: "blocking", else: "advisory"}) #{names}: #{f.message}"
      end

    blocking = Enum.count(report.findings, & &1.blocking)
    base = if report.base, do: String.slice(report.base, 0, 12), else: "no commit"

    Enum.join(
      lines ++
        ["#{report.change}: #{length(report.findings)} findings, #{blocking} blocking at #{base}"],
      "\n"
    )
  end

  defp context(root, tree, settings, change) do
    graph = Roadmap.graph(tree, ArchiveIndex.changes(root), rule: :archived)

    %{
      root: root,
      tree: tree,
      settings: settings,
      change: change,
      graph: graph,
      base: git(root, ["rev-parse", "HEAD"]),
      reach: Roadmap.reachable(graph, change.id)
    }
  end

  # Failure mode of design D1: a crashed check is one blocking finding naming it.
  defp guarded(name, fun) do
    fun.()
  rescue
    error ->
      [finding("check_failed", [], [], "the #{name} check crashed: #{Exception.message(error)}")]
  end

  @doc false
  def finding(kind, ids, changes, message, opts \\ []) do
    %{
      kind: kind,
      ids: ids,
      changes: changes,
      blocking: Keyword.get(opts, :blocking, true),
      message: message,
      commit: opts[:commit]
    }
  end

  defp ordered?(ctx, other),
    do:
      MapSet.member?(ctx.reach, other) or
        MapSet.member?(Roadmap.reachable(ctx.graph, other), ctx.change.id)

  defp placement(ctx), do: GraphPlacement.findings(ctx.root, ctx.settings, ctx.change)

  # -- overlap -----------------------------------------------------------------

  defp overlaps(ctx) do
    mine = edits(ctx.change)
    added = adds(ctx.change)

    for other <- ctx.tree.changes,
        other.id != ctx.change.id,
        shared = MapSet.intersection(MapSet.union(mine, added), edits(other)),
        MapSet.size(shared) > 0,
        not ordered?(ctx, other.id) do
      ids = Enum.sort(shared)

      finding(
        "overlap",
        ids,
        Enum.sort([ctx.change.id, other.id]),
        "#{other.id} (#{Metadata.text(other.metadata, "status") || "no status"}) also edits " <>
          "#{Enum.join(ids, ", ")} with no depends_on between them; add a depends_on from the " <>
          "later to the earlier and rebase its delta onto the earlier one's text"
      )
    end
  end

  defp edits(change) do
    for {_cap, _path, body} <- change.deltas,
        id <- Ids.modified_ids(body) ++ renamed_from(body),
        into: MapSet.new(),
        do: id
  end

  defp adds(change) do
    for {_cap, _path, body} <- change.deltas,
        id <- Ids.anchor_ids(body) -- Ids.modified_ids(body),
        into: MapSet.new(),
        do: id
  end

  defp renamed_from(body) do
    for [_, "FROM", title] <- Regex.scan(@renamed, body),
        id <- Ids.heading_ids("### Requirement: " <> title),
        do: id
  end

  # -- dangling ----------------------------------------------------------------

  defp dangling(ctx) do
    held = ScenarioLinks.requirements(ctx.root)

    ids =
      for text <- texts(ctx),
          [_, id] <- Regex.scan(@cited, text),
          not String.starts_with?(id, "fixture-"),
          not MapSet.member?(held, id),
          uniq: true,
          do: id

    unresolved =
      for f <- Citations.findings(ctx.root),
          String.starts_with?(f.file, ctx.change.dir <> "/"),
          do: finding("dangling", [], [ctx.change.id], f.message)

    for(
      id <- Enum.sort(ids),
      do:
        finding(
          "dangling",
          [id],
          [ctx.change.id],
          "#{id} is held by no living spec, open change or upstream spec"
        )
    ) ++ unresolved
  end

  defp texts(ctx) do
    files =
      for name <- ["proposal.md", "design.md"],
          {:ok, body} <- [File.read(Path.join([ctx.root, ctx.change.dir, name]))],
          do: body

    files ++ [ctx.change.tasks || ""] ++ Enum.map(ctx.change.deltas, &elem(&1, 2))
  end

  # -- dependency --------------------------------------------------------------

  defp dependencies(ctx) do
    id = ctx.change.id

    missing =
      for {^id, dep} <- ctx.graph.dangling,
          do:
            finding(
              "dependency",
              [],
              [id, dep],
              "#{id} depends on #{dep}, which names no change on the tree or in the archive index"
            )

    cycles =
      for cycle <- Roadmap.cycles(ctx.graph),
          id in cycle,
          do:
            finding(
              "dependency",
              [],
              cycle,
              "a dependency cycle: " <> Enum.join(cycle ++ [hd(cycle)], " -> ")
            )

    unbacked =
      for edge <- DependencyMet.unbacked(ctx.tree, ctx.settings),
          edge.change.id == id,
          do:
            finding(
              "dependency",
              [],
              [id, edge.dependency],
              Gatehouse.OpenSpec.Status.unbacked_message(edge)
            )

    missing ++ cycles ++ unbacked ++ chain(ctx)
  end

  defp chain(ctx) do
    case Chains.ceilings(ctx.root)[:longest_chain] do
      nil ->
        []

      ceiling ->
        roadmap = Roadmap.build(ctx.root, ctx.settings)

        case Enum.find(roadmap.changes, &(&1.id == ctx.change.id)) do
          %{wave: wave} when is_integer(wave) and wave + 1 > ceiling ->
            [
              finding(
                "dependency",
                [],
                [ctx.change.id],
                "#{ctx.change.id} ends a chain of #{wave + 1} unmet dependencies, over the ceiling #{ceiling}"
              )
            ]

          _ ->
            []
        end
    end
  end

  # -- guard -------------------------------------------------------------------

  defp guards(ctx) do
    case Guards.touched(ctx.root, ctx.change) do
      [] ->
        []

      ids ->
        [
          finding(
            "guard",
            ids,
            [ctx.change.id],
            "modifies the guards #{Enum.join(ids, ", ")}; a person approves it"
          )
        ]
    end
  end

  # -- git ---------------------------------------------------------------------

  @doc false
  def git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  rescue
    _ -> nil
  end
end
