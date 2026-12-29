defmodule Lagrange.Loop.Causes do
  @moduledoc """
  The waiting asks of a repository by their cause, as `coding-loop/FR-431`
  and `coding-loop/FR-433` read them: the runs of one addressee and two or
  more changes whose asks share a shape once change names, task ids, run ids
  and numbers are taken out are one cause, and the runs of one change that
  share an ask shape are one ask group. Both carry the 8-hex ID and the cause
  key of `coding-loop/FR-423`, so an ID stays the same between ticks and
  commands.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Decide, Delivery, Inbox, Spend}

  @type cause :: %{
          id: String.t(),
          kind: :cause | :group,
          addressee: String.t(),
          shape: String.t(),
          open: [struct()],
          answered: [struct()],
          recommended: String.t() | nil
        }

  @doc """
  The waiting runs of `root` whose ask holds no recorded answer, oldest
  first: the ones that still wait on an answer.
  """
  @spec open(Path.t()) :: [struct()]
  def open(root) do
    answered = answered(root)
    Enum.reject(Inbox.waiting(root), &(&1.id in answered))
  end

  @doc """
  The causes and ask groups of `root` with at least one open run, the causes
  first, each kind by its open runs, most first, then by age. `names` are the
  base's change names. `:open` holds the runs that still wait on an answer
  and `:answered` those whose recorded answer is not delivered yet.
  """
  @spec all(Path.t(), [String.t()]) :: [cause()]
  def all(root, names) do
    answered = answered(root)

    waiting = Enum.filter(Inbox.waiting(root), &is_binary(&1.ask))
    addressees = Decide.addressees(root, waiting)
    asks = for run <- waiting, do: %{run: run, addressee: addressees[run.id]}

    recommended = recommended(root)

    causes =
      asks
      |> Enum.group_by(&{&1.addressee, shape(&1.run, names)})
      |> Enum.filter(fn {_, members} -> several_changes?(members) end)
      |> Enum.map(fn {{addressee, shape}, members} ->
        build(:cause, "cause:#{addressee}:#{shape}", shape, members, answered, recommended)
      end)

    groups =
      asks
      |> Enum.group_by(&{&1.run.change, cause_shape(&1.run.ask) || Spend.shape(&1.run.ask)})
      |> Enum.map(fn {{change, shape}, members} ->
        build(:group, "ask:#{change}:#{shape}", shape, members, answered, recommended)
      end)

    Enum.flat_map([causes, groups], fn list ->
      list
      |> Enum.reject(&(&1.open == []))
      |> Enum.sort_by(&{-length(&1.open), stamp(hd(&1.open)), &1.id})
    end)
  end

  @doc """
  The waiting runs of `root` that the cause or ask group `id` covers now,
  oldest first, with those whose answer is recorded and those of the same
  shape addressed to the person; `nil` when no open cause or group has `id`.
  """
  @spec members(Path.t(), String.t(), [String.t()]) :: [struct()] | nil
  def members(root, id, names) do
    case Enum.find(all(root, names), &(&1.id == id)) do
      nil ->
        nil

      %{kind: :group} = group ->
        Enum.sort_by(group.open ++ group.answered, &stamp/1)

      cause ->
        person =
          for run <- Inbox.waiting(root),
              is_binary(run.ask) and shape(run, names) == cause.shape,
              Decide.addressee(root, run) == "person",
              do: run

        (cause.open ++ cause.answered ++ person)
        |> Enum.uniq_by(& &1.id)
        |> Enum.sort_by(&stamp/1)
    end
  end

  @doc "The shape of `run`'s ask with change names, its own and `names`, and task ids taken out."
  @spec shape(struct(), [String.t()]) :: String.t()
  def shape(run, names), do: cause_shape(run.ask) || named_shape(run, names)

  @doc """
  The shape every ask naming the same harness cause past its retries shares,
  whatever its log and output (`coding-loop/FR-1943`); `nil` for any other ask.
  """
  @spec cause_shape(String.t() | nil) :: String.t() | nil
  def cause_shape(ask) when is_binary(ask) do
    with [_, cause] <- Regex.run(~r/; cause: (\w+); answer every run of it/, ask),
         do: "harness cause " <> cause
  end

  def cause_shape(_ask), do: nil

  defp named_shape(run, names) do
    [run.change | names]
    |> Enum.uniq()
    |> Enum.sort_by(&(-String.length(&1)))
    |> Enum.reduce(run.ask, fn name, text ->
      if String.contains?(text, name),
        do: String.replace(text, ~r/(?<![\w-])#{Regex.escape(name)}(?![\w-])/, "CHANGE"),
        else: text
    end)
    |> String.replace(~r/\b\d+\.\d+\b/, "TASK")
    |> Spend.shape()
  end

  defp build(kind, key, shape, members, answered, recommended) do
    runs = members |> Enum.map(& &1.run) |> Enum.sort_by(&stamp/1)
    {done, open} = Enum.split_with(runs, &(&1.id in answered))

    %{
      id: id(key),
      kind: kind,
      addressee: hd(members).addressee,
      shape: shape,
      open: open,
      answered: done,
      recommended: runs |> Enum.reverse() |> Enum.find_value(&recommended[&1.id])
    }
  end

  defp several_changes?(members),
    do: members |> Enum.uniq_by(& &1.run.change) |> length() > 1

  defp answered(root), do: MapSet.new(Delivery.recorded(root), fn {run, _} -> run.id end)

  # The recommended answer an ask's item records, by the run that raised it last.
  defp recommended(root) do
    for %{data: %{"recommended" => text, "run" => run}} <- Inbox.items(root),
        is_binary(text),
        into: %{},
        do: {run, text}
  end

  defp stamp(run), do: DateTime.to_unix(run.inserted_at, :microsecond)

  defp id(key), do: :crypto.hash(:sha256, key) |> Base.encode16(case: :lower) |> binary_part(0, 8)
end
