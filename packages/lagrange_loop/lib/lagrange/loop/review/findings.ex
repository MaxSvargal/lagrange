defmodule Lagrange.Loop.Review.Findings do
  @moduledoc """
  The findings of the daily review (`coding-loop/FR-1906`, design D7 and
  D9): each lost-time figure past its bound is one finding keyed
  `review:KEY` with its lost minutes or tasks, ranked by them and matched to
  the open draft whose text names its key; the top five block that ends the
  report; and the effect check of a change an earlier report named there.
  """
  @moduledoc tier: :internal

  @status ~r/^status:\s*(\S+)\s*$/m
  @top ~r/^\d+\. review:([\w-]+): (\d+) \w+ lost; draft ([\w.-]+);/m

  # {key, figure that shows the finding, bound, figure that measures its loss, unit}
  @bounds [
    {"idle-loops", "idle_minutes", 30, "idle_minutes", "minutes"},
    {"refused-not-retried", "refused_not_retried", 0, "refused_wait_minutes", "minutes"},
    {"stale-leases", "stale_leases", 0, "stale_lease_minutes", "minutes"},
    {"migration-lock", "migration_lock_minutes", 60, "migration_lock_minutes", "minutes"},
    {"seat-index-lock", "seats_refusing", 0, "seat_lock_minutes", "minutes"},
    {"hung-forward-push", "hung_forward_pushes", 0, "hung_push_minutes", "minutes"}
  ]

  @type finding :: %{key: String.t(), lost: number(), unit: String.t(), draft: String.t() | nil}

  @doc "The findings of `figures`, most lost first, each with the open draft under `root` naming it."
  @spec rank(map(), Path.t()) :: [finding()]
  def rank(figures, root) do
    drafts = open_drafts(root)

    found =
      for {key, shown, bound, lost, unit} <- @bounds,
          is_number(figures[shown]) and figures[shown] > bound,
          do: %{key: "review:" <> key, lost: figures[lost] || figures[shown], unit: unit}

    target = figures["tasks_target"]
    ticked = figures["ticked_tasks"]

    ticks =
      if is_number(target) and is_number(ticked) and ticked < target,
        do: [%{key: "review:ticks-below-target", lost: target - ticked, unit: "tasks"}],
        else: []

    (found ++ ticks)
    |> Enum.sort_by(&{-&1.lost, &1.key})
    |> Enum.map(fn f -> Map.put(f, :draft, Enum.find_value(drafts, &named(&1, f.key))) end)
  end

  defp named({id, text}, key), do: if(text =~ ~r/#{Regex.escape(key)}\b/, do: id)

  @doc "The open drafts under `root` as `{id, the text of their markdown files}`, by id."
  @spec open_drafts(Path.t()) :: [{String.t(), String.t()}]
  def open_drafts(root) do
    for meta <-
          Path.wildcard(Path.join(root, "openspec/changes/*/.openspec.yaml"), match_dot: true)
          |> Enum.sort(),
        draft?(File.read!(meta)),
        dir = Path.dirname(meta),
        do:
          {Path.basename(dir),
           dir |> Path.join("**/*.md") |> Path.wildcard() |> Enum.map_join("\n", &File.read!/1)}
  end

  defp draft?(meta) do
    case Regex.run(@status, meta) do
      [_, status] -> status == "draft"
      nil -> true
    end
  end

  @doc "The prompt lines of `findings`."
  @spec lines([finding()]) :: [String.t()]
  def lines(findings) do
    for f <- findings do
      case f.draft do
        nil ->
          "- #{f.key}: #{f.lost} #{f.unit} lost; no open draft names it: write one whose `## Metric` names #{f.key}"

        id ->
          "- #{f.key}: #{f.lost} #{f.unit} lost; open draft #{id}: extend its `## Evidence`"
      end
    end
  end

  @doc """
  The top five block of the report: each finding with the draft that
  names, the open one or one of the committed `ids` in `worktree`, the
  owner and the expected effect of that draft's `## Metric`.
  """
  @spec top([finding()], Path.t(), [String.t()]) :: [String.t()]
  def top([], _worktree, _ids), do: []

  def top(findings, worktree, ids) do
    drafts = for {id, _} = d <- open_drafts(worktree), id in ids, do: d

    rows =
      for {f, n} <- findings |> Enum.take(5) |> Enum.with_index(1) do
        id = f.draft || Enum.find_value(drafts, &named(&1, f.key))
        metric = if id, do: metric(worktree, id), else: ""

        "#{n}. #{f.key}: #{f.lost} #{f.unit} lost; draft #{id || "none"}; " <>
          "owner #{field(metric, ~r/Owner:\s*(.+)/)}; expected effect #{field(metric, ~r/(?:Target|Effect):\s*(.+)/)}"
      end

    ["", "## Top five", "" | rows]
  end

  defp metric(worktree, id) do
    case File.read(Path.join([worktree, "openspec/changes", id, "proposal.md"])) do
      {:ok, text} -> section(text)
      {:error, _} -> ""
    end
  end

  @doc "The `## Metric` section of a proposal's `text`, `\"\"` when it has none."
  @spec section(String.t()) :: String.t()
  def section(text) do
    case Regex.run(~r/^## Metric\s*\n(.*?)(?=^## |\z)/ms, text) do
      [_, body] -> body
      nil -> ""
    end
  end

  defp field(text, re) do
    case Regex.run(re, text) do
      [_, value] -> String.trim(value)
      nil -> "not stated"
    end
  end

  @doc """
  The effect lines of the changes the daily reports under `dir` before
  `date` named in their top five, that are no longer open under `root` and
  that no earlier report measured: each `met` when its figure of
  `findings` went down, else `missed`.
  """
  @spec effects(Path.t(), String.t(), Path.t(), [finding()]) :: [String.t()]
  def effects(dir, date, root, findings) do
    reports =
      for path <- Path.wildcard(Path.join(dir, "*.md")) |> Enum.sort(),
          day = Path.basename(path, ".md"),
          day < date,
          do: {day, File.read!(path)}

    measured =
      for {_day, text} <- reports,
          [_, id] <- Regex.scan(~r/^- effect of ([\w.-]+):/m, text),
          into: MapSet.new(),
          do: id

    today = Map.new(findings, &{&1.key, &1.lost})

    for {day, text} <- Enum.take(reports, -7),
        [_, key, before, id] <- Regex.scan(@top, text),
        id != "none",
        not MapSet.member?(measured, id),
        not File.dir?(Path.join([root, "openspec/changes", id])),
        uniq: true do
      before = String.to_integer(before)
      now = today["review:" <> key] || 0
      outcome = if now < before, do: "met", else: "missed"
      "- effect of #{id}: #{outcome}, review:#{key} #{now} against #{before} on #{day}"
    end
  end
end
