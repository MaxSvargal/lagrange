defmodule Gatehouse.Tests.ItemMerge do
  @moduledoc """
  Small items of one directory in one BEAM (`testing/FR-1331`). Rank
  splitting and the cut make an item per directory, rank and bin, and each
  pays a start of its own. Items of one directory, kind, build environment
  and arguments other than test files whose predicted time is below the
  directory's floor merge, across ranks, into items of at most that floor.
  A merged item holds its files in rank order and runs at its lowest rank.
  An item of the floor or more, an item of another kind or environment,
  and an item none of whose files has a recorded time (`testing/FR-1605`)
  stays as it is. Pure: it reads and changes nothing.
  """
  @moduledoc tier: :internal

  @type item :: {term(), non_neg_integer(), tuple(), map()}

  @doc """
  `items` (`{rank, predicted_ms, {name, dir, args, env}, check}`, `check`
  holding `:kind`, `:files`, `:ranks` and `:dir`) with the small ones
  merged. `floor` is a function of the directory giving its floor in ms.
  The order of the result is not defined: the queue sorts it.
  """
  @spec merge([item()], (String.t() -> non_neg_integer())) :: [item()]
  def merge(items, floor) do
    items
    |> Enum.group_by(&group_key/1)
    |> Enum.flat_map(fn {{dir, _kind, _env, _base}, members} -> pack(members, floor.(dir)) end)
  end

  defp group_key({_rank, _ms, {_name, dir, args, env}, check}) do
    {dir, check.kind, env, base_args(args, check.files)}
  end

  defp base_args(args, files), do: Enum.take(args, length(args) - length(files))

  defp pack(members, floor) do
    {small, large} =
      Enum.split_with(members, fn {_rank, ms, _lane, _check} = item ->
        ms < floor and not unrecorded?(item)
      end)

    bins =
      small
      |> Enum.sort_by(fn {rank, _ms, {name, _, _, _}, _check} -> {rank_key(rank), name} end)
      |> Enum.reduce([], fn {_, ms, _, _} = item, bins ->
        case bins do
          [{total, parts} | rest] when total + ms <= floor ->
            [{total + ms, [item | parts]} | rest]

          _full ->
            [{ms, [item]} | bins]
        end
      end)
      |> Enum.map(fn {_total, parts} -> parts |> Enum.reverse() |> combine() end)
      |> Enum.reverse()

    large ++ bins
  end

  @doc "Whether none of `item`'s test files has a recorded time: each is in its `check.missing`."
  @spec unrecorded?(item()) :: boolean()
  def unrecorded?({_rank, _ms, _lane, %{files: [_ | _] = files} = check}),
    do: Enum.all?(files, &(&1 in Map.get(check, :missing, [])))

  def unrecorded?(_item), do: false

  defp combine([only]), do: only

  defp combine([{_rank, _ms, {name, dir, args, env}, check} | _] = parts) do
    files = Enum.flat_map(parts, fn {_r, _m, _l, c} -> c.files end)
    base = base_args(args, check.files)
    rank = parts |> Enum.map(&elem(&1, 0)) |> Enum.min_by(&rank_key/1)

    merged =
      Map.merge(check, %{
        merged: true,
        files: files,
        ranks: parts |> Enum.map(fn {_r, _m, _l, c} -> c.ranks end) |> Enum.reduce(&Map.merge/2),
        base_ms: parts |> Enum.map(fn {_r, _m, _l, c} -> c.base_ms end) |> Enum.sum(),
        predicted_ms: parts |> Enum.map(&elem(&1, 1)) |> Enum.sum(),
        missing: Enum.flat_map(parts, fn {_r, _m, _l, c} -> c.missing end)
      })

    {rank, merged.predicted_ms, {"#{name}+#{length(parts) - 1}", dir, base ++ files, env}, merged}
  end

  defp rank_key(:last), do: 1_000_000
  defp rank_key(rank), do: rank
end
