defmodule Gatehouse.OpenSpec.GraphCheck do
  @moduledoc """
  One change read against the living specs and every open change at the
  current base (`verification/FR-1343`): a facade over the existing checks
  that maps their findings to one list an approver can act on. Each finding
  has a `kind`, the requirement `ids` and `changes` it names, whether it is
  `blocking`, a `message`, and for a stale delta the landing `commit`.

  * `overlap` -- another open change edits (modifies, removes or renames) a
    requirement this one edits or adds, and neither reaches the other
    through `depends_on` (the checkout's half of `verification/FR-1137`,
    whose finder is not built yet).
  * `stale_delta` -- a MODIFIED or REMOVED block whose living text changed
    after the commit that last edited the delta (by commit, never by text,
    so an intended edit is not flagged), or whose title the living spec or
    the change that adds it holds otherwise, which `openspec archive`
    refuses (`Gatehouse.OpenSpec.ArchiveReady`).
  * `dangling` -- a cited requirement id no living spec, open change or
    upstream spec holds, and a `path:line` citation that does not resolve
    (`Gatehouse.OpenSpec.Citations`).
  * `dependency` -- a `depends_on` that names no change, a cycle, an
    unbacked edge (`verification/FR-1294`), a chain over its ceiling
    (`verification/FR-1295`), or a block that edits a requirement an open
    change adds without depending on it.
  * `guard` -- the change modifies a guard (`verification/FR-1188`).
  * `check_failed` -- a check that crashed, named.

  Reads only; the model-judged contradictions, the placement and the
  split are separate passes.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{
    ArchiveIndex,
    ArchiveReady,
    Chains,
    Citations,
    DependencyMet,
    Guards,
    Ids,
    Metadata,
    Roadmap,
    ScenarioLinks,
    Tree
  }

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
            stale_delta: &stale/1,
            dangling: &dangling/1,
            dependency: &dependencies/1,
            guard: &guards/1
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

  defp finding(kind, ids, changes, message, opts \\ []) do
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

  # -- stale delta -------------------------------------------------------------

  defp stale(ctx) do
    living = Map.new(ctx.tree.specs, fn {cap, path, body} -> {cap, {path, blocks(body)}} end)
    providers = providers(ctx)

    for {cap, delta_path, body} <- ctx.change.deltas,
        renamed = renames(body),
        {verb, title} <- ArchiveReady.claims(body),
        verb in ["MODIFIED", "REMOVED"],
        id <- Ids.heading_ids("### Requirement: " <> title),
        finding <-
          stale_claim(
            ctx,
            living[cap],
            cap,
            delta_path,
            providers,
            {verb, id, Map.get(renamed, ArchiveReady.normalize(title), title)}
          ),
        do: finding
  end

  # The RENAMED pairs of a delta, by the normalized new title: the old one.
  defp renames(body) do
    body
    |> then(&Regex.scan(@renamed, &1))
    |> Enum.chunk_every(2)
    |> Enum.flat_map(fn
      [[_, "FROM", from], [_, "TO", to]] -> [{ArchiveReady.normalize(to), from}]
      _ -> []
    end)
    |> Map.new()
  end

  defp stale_claim(ctx, living, cap, delta_path, providers, {verb, id, title}) do
    case living && elem(living, 1)[id] do
      {living_title, _text} ->
        if ArchiveReady.normalize(living_title) != ArchiveReady.normalize(title),
          do: [
            finding(
              "stale_delta",
              [id],
              [ctx.change.id],
              "#{verb} #{inspect(title)} differs from the living title #{inspect(living_title)}; " <>
                "openspec archives by title, so copy the living heading or add a RENAMED pair"
            )
          ],
          else: landed(ctx, elem(living, 0), delta_path, verb, id)

      nil ->
        provided(ctx, cap, providers[id], {verb, id, title})
    end
  end

  defp provided(ctx, cap, nil, {verb, id, _title}) do
    [
      finding(
        "stale_delta",
        [id],
        [ctx.change.id],
        "#{verb} #{id}: no living #{cap} requirement and no open change holds it"
      )
    ]
  end

  defp provided(ctx, _cap, {provider, provider_title}, {verb, id, title}) do
    title_finding =
      if ArchiveReady.normalize(provider_title) != ArchiveReady.normalize(title),
        do: [
          finding(
            "stale_delta",
            [id],
            [ctx.change.id, provider],
            "#{verb} #{inspect(title)} differs from the title #{inspect(provider_title)} " <>
              "#{provider} adds; openspec archives by title"
          )
        ],
        else: []

    order_finding =
      if MapSet.member?(ctx.reach, provider),
        do: [],
        else: [
          finding(
            "dependency",
            [id],
            [ctx.change.id, provider],
            "#{verb} #{id}, which #{provider} adds, and #{ctx.change.id} does not depend on " <>
              "#{provider}; add it to depends_on"
          )
        ]

    title_finding ++ order_finding
  end

  defp providers(ctx) do
    for other <- ctx.tree.changes,
        other.id != ctx.change.id,
        {_cap, _path, body} <- other.deltas,
        {"ADDED", title} <- ArchiveReady.claims(body),
        id <- Ids.heading_ids("### Requirement: " <> title),
        into: %{},
        do: {id, {other.id, title}}
  end

  # Design D2: the commit that last touched the delta, then the commits after
  # it on the base that changed the living block.
  defp landed(ctx, living_path, delta_path, verb, id) do
    with written when is_binary(written) <- delta_commit(ctx.root, delta_path),
         then_text when then_text != nil <- block_at(ctx.root, written, living_path, id),
         now_text when now_text != then_text <- block_at(ctx.root, "HEAD", living_path, id) do
      commit = landing(ctx.root, written, living_path, id)

      [
        finding(
          "stale_delta",
          [id],
          [ctx.change.id],
          "#{verb} #{id} was written at #{short(written)}; #{short(commit)} changed its living " <>
            "text since, so the delta would undo that edit; copy the living block again and redo the edit",
          commit: commit
        )
      ]
    else
      _ -> []
    end
  end

  defp delta_commit(root, path) do
    dirty = git(root, ["status", "--porcelain", "--", path])

    if dirty in [nil, ""],
      do: git(root, ["log", "-1", "--format=%H", "--", path]) |> blank_nil(),
      else: nil
  end

  defp landing(root, since, living_path, id) do
    (git(root, ["log", "--format=%H", "#{since}..HEAD", "--", living_path]) || "")
    |> String.split("\n", trim: true)
    |> Enum.find(fn sha ->
      block_at(root, sha, living_path, id) != block_at(root, sha <> "^", living_path, id)
    end)
  end

  defp block_at(root, rev, path, id) do
    case git(root, ["show", "#{rev}:#{path}"]) do
      nil -> nil
      body -> body |> blocks() |> Map.get(id) |> then(&(&1 && elem(&1, 1)))
    end
  end

  @doc false
  # Each requirement block of a spec body by id: `{title, text}`, the text
  # from its heading up to the next heading of level 2 or 3.
  @spec blocks(String.t()) :: %{String.t() => {String.t(), String.t()}}
  def blocks(body) do
    body
    |> String.split("\n")
    |> Enum.reduce({[], nil}, fn line, {done, open} ->
      cond do
        match = Regex.run(~r/^\#\#\#\s+Requirement:\s+(.+?)\s*$/, line) ->
          {close(open, done), {Enum.at(match, 1), [line]}}

        Regex.match?(~r/^\#\#\#?\s/, line) ->
          {close(open, done), nil}

        open ->
          {title, lines} = open
          {done, {title, [line | lines]}}

        true ->
          {done, nil}
      end
    end)
    |> then(fn {done, open} -> close(open, done) end)
    |> Enum.flat_map(fn {title, text} ->
      for id <- Ids.heading_ids("### Requirement: " <> title), do: {id, {title, text}}
    end)
    |> Map.new()
  end

  defp close(nil, done), do: done

  defp close({title, lines}, done),
    do: [{title, lines |> Enum.reverse() |> Enum.join("\n") |> String.trim()} | done]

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

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  rescue
    _ -> nil
  end

  defp blank_nil(""), do: nil
  defp blank_nil(value), do: value

  defp short(nil), do: "a commit"
  defp short(sha), do: String.slice(sha, 0, 12)
end
