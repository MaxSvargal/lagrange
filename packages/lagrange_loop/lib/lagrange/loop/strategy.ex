defmodule Lagrange.Loop.Strategy do
  @moduledoc """
  An operator's strategy (`coding-loop/FR-2052`): revisions kept as
  stateless `strategy` ledger entries keyed `strategy:OPERATOR:N`, each
  holding goals (metric, target, date, source), the priority of the
  operator's products and streams, the bets (metric, expected, kill) and
  the figures it read. A revision whose first entry for a product differs
  from another operator's newest opens one person item
  `strategy_conflict:PRODUCT`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Inbox, Orchestrator}

  @doc """
  The revision a file holds, read as a literal map and never evaluated as
  code, with its keys as strings; refused when it is no literal map, when a
  goal lacks a metric, target or date, or when it cites no figure.
  """
  @spec read(Path.t()) :: {:ok, map()} | {:error, String.t()}
  def read(path) do
    case literal_file(path) do
      {:ok, map} -> check(map)
      {:error, :enoent} -> {:error, "no revision file #{path}"}
      _ -> {:error, "#{path} holds no literal map"}
    end
  end

  @doc "The literal map a file holds, its keys as strings, never evaluated as code."
  @spec literal_file(Path.t()) :: {:ok, map()} | {:error, term()}
  def literal_file(path) do
    with {:ok, text} <- File.read(path),
         {:ok, quoted} <- Code.string_to_quoted(text),
         true <- Macro.quoted_literal?(quoted),
         %{} = map <- literal(quoted) do
      {:ok, map}
    else
      {:error, :enoent} -> {:error, :enoent}
      _ -> {:error, "#{path} holds no literal map"}
    end
  end

  defp check(rev) do
    goals = List.wrap(rev["goals"])

    missing =
      for goal <- goals, field <- ~w(metric target date), goal[field] in [nil, ""] do
        "goal #{goal["id"] || "?"} has no #{field}"
      end

    cond do
      missing != [] -> {:error, Enum.join(missing, "; ")}
      List.wrap(rev["read"]) == [] -> {:error, "the revision cites no figure under read:"}
      true -> {:ok, Map.take(rev, ~w(goals priority bets read))}
    end
  end

  defp literal({:%{}, _, pairs}),
    do: Map.new(pairs, fn {k, v} -> {to_string(literal(k)), literal(v)} end)

  defp literal({:{}, _, elems}), do: elems |> Enum.map(&literal/1) |> List.to_tuple()
  defp literal({a, b}), do: {literal(a), literal(b)}
  defp literal(list) when is_list(list), do: Enum.map(list, &literal/1)
  defp literal(value), do: value

  @doc """
  Writes the revision as `operator`'s next `strategy` entry, with `:tool`
  when a tool wrote it, then opens or revises the conflict items.
  """
  @spec set(Path.t(), String.t(), map(), keyword()) :: {:ok, struct()} | {:error, String.t()}
  def set(root, operator, rev, opts \\ []) do
    n = length(revisions(root, operator)) + 1
    data = Map.merge(rev, %{"operator" => operator, "tool" => opts[:tool]})

    with {:ok, entry} <-
           Orchestrator.put(
             root,
             "strategy",
             "strategy:#{operator}:#{n}",
             text(operator, n, rev),
             [data: data, person: operator] ++ Keyword.take(opts, [:surface])
           ) do
      conflicts(root, operator, rev)
      {:ok, entry}
    end
  end

  @doc "The newest revision of each operator, by operator."
  @spec newest(Path.t()) :: %{String.t() => struct()}
  def newest(root) do
    root
    |> Orchestrator.list(kind: "strategy")
    |> Enum.group_by(& &1.data["operator"])
    |> Map.new(fn {op, entries} -> {op, Enum.max_by(entries, &number(&1.key))} end)
  end

  @doc "`strategy show`'s lines for the newest revision of each operator."
  @spec lines(%{String.t() => struct()}) :: [String.t()]
  def lines(newest) do
    for {op, entry} <- Enum.sort(newest) do
      d = entry.data
      by = if d["tool"], do: "#{op} by #{d["tool"]}", else: op

      goals =
        for g <- List.wrap(d["goals"]),
            do: "  goal #{g["id"]}: #{g["metric"]} #{g["target"]} by #{g["date"]}"

      bets =
        for b <- List.wrap(d["bets"]),
            do: "  bet #{b["metric"]} #{b["expected"]}, kill: #{b["kill"]}"

      Enum.join(
        ["#{entry.key} (#{by}): priority #{Enum.join(List.wrap(d["priority"]), ", ")}"] ++
          goals ++ bets ++ ["  read: #{Enum.join(List.wrap(d["read"]), "; ")}"],
        "\n"
      )
    end
  end

  defp revisions(root, operator),
    do: Enum.filter(Orchestrator.list(root, kind: "strategy"), &(&1.data["operator"] == operator))

  defp number(key), do: key |> String.split(":") |> List.last() |> String.to_integer()

  defp text(operator, n, rev) do
    "strategy #{operator} r#{n}: #{length(List.wrap(rev["goals"]))} goals, " <>
      "first #{List.first(List.wrap(rev["priority"])) || "none"}, " <>
      "#{length(List.wrap(rev["bets"]))} bets, cites #{length(List.wrap(rev["read"]))} figures"
  end

  defp conflicts(root, operator, rev) do
    mine = firsts(rev["priority"])

    for {other, entry} <- newest(root),
        other != operator,
        theirs = firsts(entry.data["priority"]),
        {product, first} <- mine,
        their_first = theirs[product],
        their_first && their_first != first do
      key = "strategy_conflict:" <> product

      reason =
        "strategy conflict on #{product}: #{operator} puts #{first} first, #{other} puts #{their_first} first"

      Inbox.open(root, %{
        kind: "strategy_conflict",
        addressee: "person",
        key: key,
        reason: reason,
        data: %{"product" => product, "operators" => [operator, other]}
      })

      Inbox.revise(root, key, reason)
    end
  end

  defp firsts(priority) do
    priority
    |> List.wrap()
    |> Enum.reverse()
    |> Map.new(&{&1 |> to_string() |> String.split("/") |> hd(), to_string(&1)})
  end
end
