defmodule Gatehouse.OpenSpec.Land.Split do
  @moduledoc """
  The plan of a red train (`coding-loop/FR-850` as SCR-001 and SCR-002 of
  `keep-one-train-in-flight` amend it): a tree red of more than one entry
  splits in two halves in queue order, the first holding floor(n/2); a tree
  red of one entry holds that culprit with a record of its branch and head;
  a red of the host or the base reruns the train once, then holds it all;
  a refusal at the door requeues it (`coding-loop/FR-850/S3`).
  `next_group/1` picks the half proved next, `refused/2` keeps a head red
  alone twice out of a train.
  """
  @moduledoc tier: :internal

  @type plan ::
          {:split, [[map()]]}
          | {:hold, map(), map()}
          | {:rerun, [map()]}
          | {:requeue, [map()]}
          | {:hold_all, String.t()}

  @doc """
  The plan after `entries`' train went red with `verdict` (`"step"`,
  `"log"`, and the host's marks `"overload"`, `"door"`, `"exit"`,
  `"base_red"`, the steps red on the train's base too), the train already
  rerun `reruns` times for a host or base red.
  """
  @spec red([map()], map(), non_neg_integer()) :: plan()
  def red(entries, verdict, reruns) do
    case {cause(verdict), entries} do
      {"door", entries} -> {:requeue, entries}
      {nil, [entry]} -> {:hold, entry, record(entry, verdict)}
      {nil, entries} -> {:split, halves(entries)}
      {_cause, entries} when reruns == 0 -> {:rerun, entries}
      {cause, _entries} -> {:hold_all, cause}
    end
  end

  @doc "The host's or the base's cause of a red `verdict`, nil for the tree's."
  @spec cause(map()) :: String.t() | nil
  def cause(verdict) do
    cond do
      verdict["overload"] == true -> "overload"
      verdict["door"] == true -> "door"
      verdict["exit"] == 137 -> "killed"
      verdict["step"] in (verdict["base_red"] || []) -> "base"
      true -> nil
    end
  end

  defp halves(entries), do: entries |> Enum.split(div(length(entries), 2)) |> Tuple.to_list()

  defp record(entry, verdict) do
    %{
      "branch" => entry["branch"],
      "head" => entry["head"],
      "step" => verdict["step"],
      "log" => verdict["log"]
    }
  end

  @doc """
  The half proved next and the others: the fewest entries first, on a tie
  the one whose oldest entry was queued first. Nil with no half.
  """
  @spec next_group([[map()]]) :: {[map()], [[map()]]} | nil
  def next_group([]), do: nil

  def next_group(groups) do
    group =
      Enum.min_by(groups, &{length(&1), &1 |> Enum.map(fn e -> e["queued"] end) |> Enum.min()})

    {group, List.delete(groups, group)}
  end

  @doc """
  Splits `entries` into those that may join a train and those whose branch
  head `alone` (the records of `red/3`'s holds) holds red alone twice or
  more, each with the log paths of those holds.
  """
  @spec refused([map()], [map()]) :: {[map()], [{map(), [String.t()]}]}
  def refused(entries, alone) do
    Enum.reduce(Enum.reverse(entries), {[], []}, fn entry, {ok, refused} ->
      logs =
        for r <- alone,
            r["branch"] == entry["branch"] and r["head"] == entry["head"],
            do: r["log"]

      if length(logs) >= 2, do: {ok, [{entry, logs} | refused]}, else: {[entry | ok], refused}
    end)
  end
end
