defmodule Gatehouse.OpenSpec.Land.Train do
  @moduledoc """
  Forms the next train of a repository's land queue (`coding-loop/FR-849`,
  design D2 of `keep-one-train-in-flight`): `due?/3` is the settle window and
  the maximum wait, `pick/2` takes at most `land: [max_lanes:]` entries,
  approvals first, `form/3` merges them in queue order onto the base in a
  throwaway worktree, `drain/3` proves and lands a queue train by train, and
  `keep/4` keeps a flight whose base moved by paths it does not touch
  (`coding-loop/FR-1890`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Land.{Split, Steps, Store}

  @defaults %{
    settle_s: 300,
    max_wait_s: 1200,
    max_lanes: 3,
    train_refs: ["land/", "train/"],
    keep_flight: true
  }

  @type settings :: %{
          settle_s: pos_integer(),
          max_wait_s: pos_integer(),
          max_lanes: pos_integer(),
          train_refs: [String.t()],
          keep_flight: boolean()
        }

  @doc """
  The train settings of `land:` in the `.gatehouse.exs` of `root`, or of a
  keyword list given in its place, with the defaults for the keys it lacks.
  """
  @spec settings(Path.t() | keyword()) :: settings()
  def settings(root) when is_binary(root), do: root |> land() |> settings()

  def settings(land) when is_list(land) do
    Enum.reduce(Map.keys(@defaults), @defaults, fn key, acc ->
      case Keyword.fetch(land, key) do
        {:ok, value} -> Map.put(acc, key, check(key, value))
        :error -> acc
      end
    end)
  end

  defp land(root), do: Gatehouse.Config.section(:land, root)

  defp check(:train_refs, refs) when is_list(refs) and refs != [] do
    if Enum.all?(refs, &(is_binary(&1) and &1 != "")), do: refs, else: refuse(:train_refs, refs)
  end

  defp check(:train_refs, refs), do: refuse(:train_refs, refs)
  defp check(:keep_flight, value) when is_boolean(value), do: value
  defp check(:keep_flight, value), do: refuse(:keep_flight, value)
  defp check(_key, value) when is_integer(value) and value > 0, do: value
  defp check(key, value), do: refuse(key, value)

  defp refuse(:keep_flight, value),
    do: raise(ArgumentError, "land: [keep_flight:] must be true or false, got #{inspect(value)}")

  defp refuse(:train_refs, value),
    do:
      raise(
        ArgumentError,
        "land: [train_refs:] must be a list of ref prefixes, got #{inspect(value)}"
      )

  defp refuse(key, value),
    do: raise(ArgumentError, "land: [#{key}:] must be a positive integer, got #{inspect(value)}")

  @doc """
  True when a train is due from `entries` at `now`: the newest was queued
  `settle_s` or more ago, or the oldest `max_wait_s` or more ago. An entry
  without a readable `"queued"` counts as queued long ago.
  """
  @spec due?([map()], DateTime.t(), settings()) :: boolean()
  def due?([], _now, _settings), do: false

  def due?(entries, now, settings) do
    ages = Enum.map(entries, &age(&1, now))
    Enum.min(ages) >= settings.settle_s or Enum.max(ages) >= settings.max_wait_s
  end

  defp age(entry, now) do
    case DateTime.from_iso8601(entry["queued"] || "") do
      {:ok, queued, _} -> DateTime.diff(now, queued)
      _ -> :infinity
    end
  end

  @doc """
  Splits `entries` (queue order) into the train's and the rest: at most
  `max_lanes`, entries that name changes to approve first, then the oldest.
  Both lists keep queue order.
  """
  @spec pick([map()], settings()) :: {[map()], [map()]}
  def pick(entries, settings) do
    chosen =
      entries
      |> Enum.with_index()
      |> Enum.sort_by(fn {entry, i} -> {if(approves?(entry), do: 0, else: 1), i} end)
      |> Enum.take(settings.max_lanes)
      |> MapSet.new(fn {_entry, i} -> i end)

    {taken, rest} = entries |> Enum.with_index() |> Enum.split_with(fn {_, i} -> i in chosen end)
    {Enum.map(taken, &elem(&1, 0)), Enum.map(rest, &elem(&1, 0))}
  end

  defp approves?(entry), do: (entry["approve"] || []) != []

  @doc """
  Merges `entries` in turn at their queued heads onto `opts[:base]` in a new
  worktree `opts[:dir]/NAME` on branch `train/NAME` (`opts[:name]`). An entry
  whose merge fails is aborted and held with the conflicting paths. A train
  of no entry removes its worktree and branch (`worktree: nil`).
  """
  @spec form(Path.t(), [map()], keyword()) ::
          {:ok,
           %{
             branch: String.t() | nil,
             worktree: Path.t() | nil,
             merged: [map()],
             held: [%{entry: map(), paths: [String.t()]}]
           }}
          | {:error, String.t()}
  def form(root, entries, opts) do
    name = Keyword.fetch!(opts, :name)
    branch = "train/" <> name
    path = Path.join(Keyword.fetch!(opts, :dir), name)
    File.mkdir_p!(Path.dirname(path))

    with {:ok, _} <-
           Steps.git(root, [
             "worktree",
             "add",
             "-q",
             "-b",
             branch,
             path,
             Keyword.fetch!(opts, :base)
           ]) do
      {merged, held} = Enum.reduce(entries, {[], []}, &merge(path, branch, &1, &2))

      train = %{
        branch: branch,
        worktree: path,
        merged: Enum.reverse(merged),
        held: Enum.reverse(held)
      }

      if merged == [] do
        {:ok, _} = Steps.git(root, ["worktree", "remove", "--force", path])
        {:ok, _} = Steps.git(root, ["branch", "-q", "-D", branch])
        {:ok, %{train | branch: nil, worktree: nil}}
      else
        {:ok, train}
      end
    end
  end

  defp merge(path, branch, entry, {merged, held}) do
    message = "Merge #{entry["branch"]} into #{branch}"

    case Steps.git(path, ["merge", "-q", "--no-ff", "--no-edit", "-m", message, entry["head"]]) do
      {:ok, _} ->
        {[entry | merged], held}

      {:error, _} ->
        {:ok, out} = Steps.git(path, ["diff", "--name-only", "--diff-filter=U"])
        Steps.git(path, ["merge", "--abort"])
        {merged, [%{entry: entry, paths: String.split(out, "\n", trim: true)} | held]}
    end
  end

  @doc """
  Decides a train in flight whose base moved from `old` to `new`
  (`coding-loop/FR-1890`). When the paths `old..new` changed meet no path an
  entry of `train.merged` changed since `old` (a rename counts by both
  names), `new` is merged into the train's worktree and one `flight_kept`
  row is written to the land log (`opts[:log]`, default the queue of
  `root`): `{:kept, row}`. A shared path, a failed path read, a failed merge
  (aborted) or `keep_flight: false` (`opts[:settings]`) give
  `{:requeue, "base moved"}`.
  """
  @spec keep(Path.t(), map(), {String.t(), String.t()}, keyword()) ::
          {:kept, map()} | {:requeue, String.t()}
  def keep(root, %{worktree: path, branch: branch, merged: merged}, {old, new}, opts \\ []) do
    settings = opts[:settings] || settings(root)

    with true <- settings.keep_flight,
         {:ok, hotfix} <- changed(root, [old, new]),
         {:ok, train} <- entry_paths(root, old, merged),
         true <- MapSet.disjoint?(hotfix, train),
         :ok <- merge_base(path, branch, new) do
      row = %{
        "outcome" => "flight_kept",
        "branch" => branch,
        "old_base" => old,
        "new_base" => new,
        "entries" => Enum.map(merged, & &1["branch"]),
        "time" =>
          (opts[:now] || DateTime.utc_now())
          |> DateTime.truncate(:second)
          |> DateTime.to_iso8601()
      }

      Store.log(opts[:log] || Store.dir(root), row)
      {:kept, row}
    else
      _ -> {:requeue, "base moved"}
    end
  end

  defp entry_paths(root, old, merged) do
    Enum.reduce_while(merged, {:ok, MapSet.new()}, fn entry, {:ok, acc} ->
      case changed(root, [old <> "..." <> entry["head"]]) do
        {:ok, paths} -> {:cont, {:ok, MapSet.union(acc, paths)}}
        error -> {:halt, error}
      end
    end)
  end

  defp changed(root, range) do
    with {:ok, out} <- Steps.git(root, ["diff", "--name-only", "--no-renames" | range]) do
      {:ok, out |> String.split("\n", trim: true) |> MapSet.new()}
    end
  end

  defp merge_base(path, branch, new) do
    message = "Merge the moved base #{String.slice(new, 0, 12)} into #{branch}"

    case Steps.git(path, ["merge", "-q", "--no-ff", "--no-edit", "-m", message, new]) do
      {:ok, _} ->
        :ok

      {:error, _} ->
        Steps.git(path, ["merge", "--abort"])
        :failed
    end
  end

  @doc """
  Proves and lands `entries` (queue order, all due) train by train, each of
  at most `max_lanes`: `opts[:prove]` takes a train's entries and returns
  `:green` or `{:red, verdict}`, `opts[:land]` lands a green train's entries.
  A red train follows the plan of `Gatehouse.OpenSpec.Land.Split`: its halves
  are proved before any queued entry, the smallest first, and a head red
  alone twice (`opts[:alone]`, the records of earlier holds) joins no train.
  `opts[:arrivals]` maps a proof's number to the entries queued while it
  ran. A refusal at the door puts the train back at its place, in the queue
  or as its half, and ends the drain. Returns the landed and held entries,
  the entries still queued and the halves still to prove, the alone records
  and the count of proofs.
  """
  @spec drain([map()], settings(), keyword()) :: %{
          landed: [map()],
          held: [%{entry: map(), why: map()}],
          queued: [map()],
          groups: [[map()]],
          alone: [map()],
          proofs: non_neg_integer()
        }
  def drain(entries, settings, opts) do
    state = %{
      queue: entries,
      groups: [],
      alone: opts[:alone] || [],
      arrivals: opts[:arrivals] || %{},
      landed: [],
      held: [],
      proofs: 0,
      stop: false
    }

    run(state, settings, Keyword.fetch!(opts, :prove), Keyword.fetch!(opts, :land))
  end

  defp run(%{stop: true} = s, _settings, _prove, _land) do
    %{
      landed: Enum.reverse(s.landed),
      held: Enum.reverse(s.held),
      queued: s.queue,
      groups: s.groups,
      alone: s.alone,
      proofs: s.proofs
    }
  end

  defp run(%{queue: [], groups: []} = s, settings, prove, land),
    do: run(%{s | stop: true}, settings, prove, land)

  defp run(s, settings, prove, land) do
    {train, source, s} = next(s, settings)
    {train, refused} = Split.refused(train, s.alone)

    s =
      Enum.reduce(refused, s, fn {entry, logs}, s ->
        hold(s, entry, %{"step" => "formed", "logs" => logs})
      end)

    s = if train == [], do: s, else: prove(s, {train, source}, 0, prove, land)
    run(s, settings, prove, land)
  end

  defp next(s, settings) do
    case Split.next_group(s.groups) do
      {group, groups} ->
        {group, :group, %{s | groups: groups}}

      nil ->
        {train, rest} = pick(s.queue, settings)
        {train, :queue, %{s | queue: rest}}
    end
  end

  defp prove(s, {train, source} = taken, reruns, prove, land) do
    proofs = s.proofs + 1
    verdict = prove.(train)
    s = %{s | proofs: proofs, queue: s.queue ++ Map.get(s.arrivals, proofs, [])}

    case verdict do
      :green ->
        land.(train)
        %{s | landed: Enum.reverse(train, s.landed)}

      {:red, verdict} ->
        case Split.red(train, verdict, reruns) do
          {:split, halves} ->
            %{s | groups: s.groups ++ halves}

          {:hold, entry, record} ->
            s |> hold(entry, verdict) |> Map.update!(:alone, &[record | &1])

          {:rerun, _train} ->
            prove(s, taken, reruns + 1, prove, land)

          {:requeue, train} ->
            %{requeue(s, train, source) | stop: true}

          {:hold_all, cause} ->
            Enum.reduce(train, s, &hold(&2, &1, Map.put(verdict, "cause", cause)))
        end
    end
  end

  defp requeue(s, train, :group), do: %{s | groups: [train | s.groups]}
  defp requeue(s, train, :queue), do: %{s | queue: Enum.sort_by(train ++ s.queue, & &1["queued"])}

  defp hold(s, entry, why), do: %{s | held: [%{entry: entry, why: why} | s.held]}
end
