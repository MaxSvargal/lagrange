defmodule Gatehouse.OpenSpec.GraphCheck.StaleDelta do
  @moduledoc """
  The `stale_delta` pass of the graph check (`verification/FR-1343`, design
  D2): a MODIFIED or REMOVED block whose living text changed after the
  commit that last edited the delta (by commit, never by text, so an
  intended edit is not flagged), or whose title the living spec or the
  change that adds it holds otherwise, which `openspec archive` refuses.
  """
  @moduledoc tier: :internal

  import Gatehouse.OpenSpec.GraphCheck, only: [finding: 4, finding: 5, git: 2]

  alias Gatehouse.OpenSpec.{ArchiveReady, Ids}

  @renamed ~r/^-\s+(FROM|TO):\s+`\#\#\#\s+Requirement:\s+(.+)`\s*$/m

  @doc "The stale-delta findings of the change in `ctx`."
  @spec findings(map()) :: [Gatehouse.OpenSpec.GraphCheck.finding()]
  def findings(ctx) do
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

  @doc """
  Each requirement block of a spec body by id: `{title, text}`, the text
  from its heading up to the next heading of level 2 or 3.
  """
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

  defp blank_nil(""), do: nil
  defp blank_nil(value), do: value

  defp short(nil), do: "a commit"
  defp short(sha), do: String.slice(sha, 0, 12)
end
