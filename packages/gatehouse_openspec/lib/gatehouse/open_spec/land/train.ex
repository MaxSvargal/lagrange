defmodule Gatehouse.OpenSpec.Land.Train do
  @moduledoc """
  Forms the next train of a repository's land queue (`coding-loop/FR-849`,
  design D2 of `keep-one-train-in-flight`): `due?/3` is the settle window and
  the maximum wait, `pick/2` takes at most `land: [max_lanes:]` entries,
  approvals first, `form/3` merges them in queue order onto the base in a
  throwaway worktree, and `drain/3` proves and lands a queue train by train.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Land.Steps

  @defaults %{settle_s: 300, max_wait_s: 1200, max_lanes: 3, train_refs: ["land/", "train/"]}

  @type settings :: %{
          settle_s: pos_integer(),
          max_wait_s: pos_integer(),
          max_lanes: pos_integer(),
          train_refs: [String.t()]
        }

  @doc """
  The train settings of `land:` in the `.gatehouse.exs` of `root`, or of a
  keyword list given in its place, with the defaults for the keys it lacks.
  """
  @spec settings(Path.t() | keyword()) :: settings()
  def settings(root) when is_binary(root), do: root |> land() |> settings()

  def settings(land) when is_list(land) do
    Enum.reduce([:settle_s, :max_wait_s, :max_lanes, :train_refs], @defaults, fn key, acc ->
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
  defp check(_key, value) when is_integer(value) and value > 0, do: value
  defp check(key, value), do: refuse(key, value)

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
  Proves and lands `entries` (queue order, all due) train by train, each of
  at most `max_lanes`: `opts[:prove]` takes a train's entries and returns
  `:green` or `{:red, verdict}`, `opts[:land]` lands a green train's entries.
  A red train holds its entries. Returns the landed and held entries and the
  count of proofs.
  """
  @spec drain([map()], settings(), keyword()) :: %{
          landed: [map()],
          held: [%{entry: map(), why: term()}],
          proofs: non_neg_integer()
        }
  def drain(entries, settings, opts) do
    prove = Keyword.fetch!(opts, :prove)
    land = Keyword.fetch!(opts, :land)
    drain(entries, settings, prove, land, %{landed: [], held: [], proofs: 0})
  end

  defp drain([], _settings, _prove, _land, acc),
    do: %{acc | landed: Enum.reverse(acc.landed), held: Enum.reverse(acc.held)}

  defp drain(queue, settings, prove, land, acc) do
    {train, rest} = pick(queue, settings)
    acc = %{acc | proofs: acc.proofs + 1}

    acc =
      case prove.(train) do
        :green ->
          land.(train)
          %{acc | landed: Enum.reverse(train, acc.landed)}

        {:red, verdict} ->
          held = for entry <- train, do: %{entry: entry, why: verdict}
          %{acc | held: Enum.reverse(held, acc.held)}
      end

    drain(rest, settings, prove, land, acc)
  end
end
