defmodule Lagrange.Loop.Steward.Backlog do
  @moduledoc """
  The steward's daily backlog pass (`verification/FR-9126`): each open change
  of main with every task ticked, that nothing runs and that
  `Gatehouse.OpenSpec.ArchiveReady` has no reason against, is archived in its
  own commit (`Lagrange.Loop.Finish.archive/3`), and the commits land together
  through `mix lagrange.ship`. A ticked change that stays open is one line of
  the day's digest entry with its reason, beside the count of near-duplicate
  and stale changes (`verification/FR-9125`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.{ArchiveReady, BacklogHygiene, Tasks, Tree}
  alias Lagrange.Loop.{Claims, Finish, Git, Worktree}
  alias Lagrange.Loop.Steward.{Digest, HandbackLand, Repository}
  alias Lagrange.Loop.Store.Loop

  @ran_days 30

  @type outcome :: %{archived: [String.t()], open: [{String.t(), String.t()}]}

  @doc """
  One pass over the main of the repository at `root`, named `repo`, at `now`.
  Options: `:config` (the repository's `loop:` settings), `:ship` (the landing
  verb, of the root and a commit) and `:notify` (as `Digest.add/5` takes it).
  """
  @spec run(Path.t(), String.t(), DateTime.t(), keyword()) :: outcome()
  def run(root, repo, now, opts \\ []) do
    if Repository.origin?(root), do: Git.run(root, ["fetch", "-q", "origin"])

    name = "backlog-" <> Date.to_iso8601(DateTime.to_date(now))
    branch = "steward/" <> name
    dir = Path.join([Path.dirname(root), Path.basename(root) <> ".loop", name])
    config = opts[:config] || []
    clear(root, dir, branch)

    try do
      case Worktree.create(root, dir, branch, Repository.main(root),
             prepare: config[:archive] not in [nil, []]
           ) do
        {:error, reason} -> raise "no worktree of main: #{inspect(reason)}"
        _created -> :ok
      end

      outcome = root |> archived(dir, repo, config) |> landed(root, dir, opts)
      report(root, repo, now, outcome, hygiene(dir, repo, now), opts)
      outcome
    after
      clear(root, dir, branch)
    end
  end

  defp archived(root, dir, repo, config) do
    live = for loop <- loops(repo), is_nil(loop.outcome), id <- loop.changes, do: id
    claims = Claims.read(root)

    for change <- Tree.load(dir, Gatehouse.OpenSpec.settings(dir)).changes,
        ticked?(change.tasks),
        reduce: %{archived: [], open: []} do
      acc ->
        case archive(dir, change.id, live, claims, config) do
          :ok -> Map.update!(acc, :archived, &(&1 ++ [change.id]))
          {:open, reason} -> Map.update!(acc, :open, &(&1 ++ [{change.id, reason}]))
        end
    end
  end

  defp ticked?(body) do
    tasks = Tasks.parse(body)
    tasks != [] and Enum.all?(tasks, &(&1.box == :ticked))
  end

  defp archive(dir, id, live, claims, config) do
    with false <- id in live and {:open, "a live loop runs it"},
         nil <- claims[id] && {:open, "claimed by #{claims[id]}"},
         [] <- ArchiveReady.reasons(dir, id),
         {:ok, _sha} <- Finish.archive(dir, id, config[:archive] || []) do
      :ok
    else
      {:open, reason} ->
        {:open, reason}

      [_ | _] = reasons ->
        {:open, Enum.join(reasons, "; ")}

      {:error, findings} ->
        {:open, "the archive failed: " <> Enum.map_join(findings, "; ", &inspect/1)}

      {:refused, tail} ->
        {:open, "the archive commit was refused: " <> tail}
    end
  end

  # One landing for every archive: each adds a row to the one index, so
  # branches of their own would conflict.
  defp landed(%{archived: []} = outcome, _root, _dir, _opts), do: outcome

  defp landed(outcome, root, dir, opts) do
    case (opts[:ship] || (&HandbackLand.ship(&1, [&2]))).(
           root,
           Git.run!(dir, ["rev-parse", "HEAD"])
         ) do
      {_out, 0} ->
        outcome

      {out, _status} ->
        reason = "the landing failed: " <> String.slice(out, -400, 400)
        open = Enum.map(outcome.archived, &{&1, reason})
        %{archived: [], open: outcome.open ++ open}
    end
  end

  defp hygiene(dir, repo, now) do
    since = DateTime.add(now, -@ran_days, :day)

    ran =
      for loop <- loops(repo),
          DateTime.compare(loop.inserted_at, since) != :lt,
          id <- loop.changes,
          do: id

    {length(BacklogHygiene.pairs(dir)), length(BacklogHygiene.stale(dir, now: now, ran: ran))}
  end

  # A loop records the checkout it runs in, which need not be the steward's.
  defp loops(repo) do
    since = DateTime.add(DateTime.utc_now(), -@ran_days, :day)

    loops =
      Loop
      |> Ash.Query.filter(is_nil(outcome) or inserted_at >= ^since)
      |> Ash.Query.select([:repo_root, :changes, :outcome, :inserted_at])
      |> Ash.read!()

    roots =
      for root <- loops |> Enum.map(& &1.repo_root) |> Enum.uniq(),
          Repository.name(root) == repo,
          do: root

    Enum.filter(loops, &(&1.repo_root in roots))
  end

  defp report(_root, _repo, _now, %{archived: [], open: []}, {0, 0}, _opts), do: :ok

  defp report(root, repo, now, outcome, {pairs, stale}, opts) do
    lines =
      for({id, reason} <- outcome.open, do: "#{id} stays open: #{reason}") ++
        for(id <- outcome.archived, do: "#{id} archived") ++
        [
          "#{pairs} near-duplicate pair(s) and #{stale} stale change(s), " <>
            "named by `mix gatehouse.openspec.backlog --hygiene`"
        ]

    entry = %{
      key: "backlog:#{Date.to_iso8601(DateTime.to_date(now))}",
      kind: "backlog",
      text: Enum.join(lines, "; ")
    }

    Digest.add(root, now, entry, opts[:notify], repo)
  end

  defp clear(root, dir, branch) do
    _ = Git.run(root, ["worktree", "remove", "--force", dir])
    _ = Git.run(root, ["branch", "-D", branch])
  end
end
