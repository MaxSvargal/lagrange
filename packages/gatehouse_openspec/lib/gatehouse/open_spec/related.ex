defmodule Gatehouse.OpenSpec.Related do
  @moduledoc """
  Open changes and living requirements ranked by term overlap with some
  words (`verification/FR-1306`): the score of an entry is the sum over the
  query's terms of `tf * log(N / df)`, divided by `sqrt(length)`. Reads only.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Metadata, Tree}

  @stop ~w(the and for are with that this from into not but any all can has have its was were will
           when then than them they each only per via out one two use used uses new)

  @doc "At most `top` lines, `score kind id title`, best first."
  @spec rank(Path.t(), String.t(), pos_integer()) :: [String.t()]
  def rank(root, words, top) do
    root
    |> scored(words)
    |> Enum.filter(fn {score, _} -> score > 0 end)
    |> Enum.sort_by(fn {score, e} -> {-score, e.id} end)
    |> Enum.take(top)
    |> Enum.map(fn {score, e} ->
      "#{:erlang.float_to_binary(score, decimals: 3)} #{e.kind} #{e.id} #{e.title}"
    end)
  end

  @doc """
  The score `rank/3` gives each entry whose id is in `ids`, as a number.
  `words` is a text, or `{:change, id}` for that open change's own text.
  """
  @spec score(Path.t(), String.t() | {:change, String.t()}, [String.t()]) :: %{
          String.t() => float()
        }
  def score(root, words, ids) do
    for {score, e} <- scored(root, words), e.id in ids, into: %{}, do: {e.id, score}
  end

  @doc """
  The score of each open change's own text against each other open change
  (`verification/FR-9125`), `{from, to} => score`, zero scores left out.
  """
  @spec pair_scores(Path.t()) :: %{{String.t(), String.t()} => float()}
  def pair_scores(root) do
    indexed = indexed(root)
    {total, df} = weights(indexed)
    changes = for {%{kind: "change" <> _} = e, ts} <- indexed, do: {e.id, ts}

    holders =
      for {id, ts} <- changes, {t, n} <- Enum.frequencies(ts), reduce: %{} do
        acc -> Map.update(acc, t, [{id, n}], &[{id, n} | &1])
      end

    lengths = Map.new(changes, fn {id, ts} -> {id, length(ts)} end)

    for {from, ts} <- changes, {to, sum} <- sums(from, ts, holders, total, df), into: %{} do
      {{from, to}, sum / :math.sqrt(max(lengths[to], 1))}
    end
  end

  defp sums(from, ts, holders, total, df) do
    for t <- Enum.uniq(ts), {to, n} <- holders[t], to != from, reduce: %{} do
      acc ->
        weight = n * :math.log(total / df[t])
        Map.update(acc, to, weight, &(&1 + weight))
    end
  end

  defp scored(root, words) do
    indexed = indexed(root)
    {total, df} = weights(indexed)

    words =
      case words do
        {:change, id} -> Enum.find_value(indexed, "", fn {e, _} -> e.id == id and e.text end)
        text -> text
      end

    query = words |> terms() |> Enum.uniq()

    Enum.map(indexed, fn {e, ts} ->
      freq = Enum.frequencies(ts)

      score =
        Enum.sum(for t <- query, n = freq[t], do: n * :math.log(total / df[t])) /
          :math.sqrt(max(length(ts), 1))

      {score, e}
    end)
  end

  defp indexed(root) do
    tree = Tree.load(root, Gatehouse.OpenSpec.settings(root))

    for e <-
          Enum.map(tree.changes, &change(root, &1)) ++ Enum.flat_map(tree.specs, &requirements/1),
        do: {e, terms(e.text)}
  end

  defp weights(indexed) do
    df =
      Enum.reduce(indexed, %{}, fn {_, ts}, acc ->
        ts |> Enum.uniq() |> Enum.reduce(acc, &Map.update(&2, &1, 1, fn n -> n + 1 end))
      end)

    {length(indexed), df}
  end

  defp terms(text) do
    ~r/[a-z0-9]{3,}/
    |> Regex.scan(String.downcase(text))
    |> List.flatten()
    |> Kernel.--(@stop)
    |> Enum.reject(&(&1 in @stop))
  end

  defp change(root, change) do
    proposal =
      case File.read(Path.join([root, change.dir, "proposal.md"])) do
        {:ok, text} -> text
        _ -> ""
      end

    why =
      case Regex.run(~r/^## Why\s*\n(.*?)(?=^## |\z)/ms, proposal) do
        [_, body] -> String.trim(body)
        nil -> ""
      end

    headings =
      for {_, _, body} <- change.deltas,
          [_, h] <- Regex.scan(~r/^### Requirement:\s*(.+)$/m, body),
          do: h

    %{
      id: change.id,
      kind: "change (#{Metadata.text(change.metadata, "status")})",
      title: why |> String.split("\n", parts: 2) |> hd() |> String.slice(0, 100),
      text: Enum.join([String.replace(change.id, "-", " "), why | headings], "\n")
    }
  end

  defp requirements({_cap, _path, body}) do
    for [_, id, rest] <- Regex.scan(~r/^### Requirement:\s*`([^`]+)`(.*?)(?=^### |\z)/ms, body) do
      [head | more] = String.split(rest, "\n", parts: 2)
      text = more |> Enum.join() |> String.split("#### Scenario", parts: 2) |> hd()
      %{id: id, kind: "requirement", title: String.trim(head, " -—"), text: head <> "\n" <> text}
    end
  end
end
