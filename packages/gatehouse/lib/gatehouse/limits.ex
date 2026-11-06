defmodule Gatehouse.Limits do
  @moduledoc """
  The owner's view of every limit (`verification/FR-1092`): each
  `ratchets:` entry with its band, and every doc byte row and complexity
  row over its limit with its size, row and owner, whichever diff caused
  it. Docs are ordered by size times the sessions that read them when
  reads are given, else by size, saying that no reads were found. `mix
  gatehouse.limits` prints it; it writes nothing and never fails.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Bookkeeping, Complexity, Config, DocRules}
  alias Gatehouse.DocRules.Limits, as: DocLimits

  @type over :: %{
          key: String.t(),
          size: non_neg_integer(),
          row: non_neg_integer(),
          owner: String.t()
        }

  @doc "Each doc byte row over its limit under `root`, with its size, row and owner."
  @spec docs_over(Path.t()) :: [over()]
  def docs_over(root \\ Config.root()) do
    settings = DocRules.settings(root)

    case settings[:bytes] do
      nil ->
        []

      file ->
        text = File.read!(Path.join(root, file))
        docs = root |> DocRules.docs() |> DocLimits.warm(settings[:cold])
        sizes = Map.new(docs, fn {path, text} -> {path, byte_size(text)} end)
        paths = Map.keys(sizes)
        entry = Bookkeeping.ratchet(file, Bookkeeping.settings(root)) || []

        for {_n, %{key: key, values: [value | _]} = row} <- Bookkeeping.numbered(:bytes, text),
            limit = String.to_integer(value),
            members = DocLimits.members(key, paths),
            members != [],
            size = members |> Enum.map(&sizes[&1]) |> Enum.sum(),
            size > limit,
            do: %{
              key: key,
              size: size,
              row: limit,
              owner: row.owner || entry[:owner] || "no owner"
            }
    end
  end

  @doc """
  `overs` ordered by size times `reads` (`%{path => sessions}`) when given,
  else by size; the largest first.
  """
  @spec rank([over()], %{String.t() => non_neg_integer()} | nil) :: [over()]
  def rank(overs, nil), do: Enum.sort_by(overs, &{-&1.size, &1.key})
  def rank(overs, reads), do: Enum.sort_by(overs, &{-&1.size * Map.get(reads, &1.key, 0), &1.key})

  @doc "The report's lines for the project at `root`; `reads` as `rank/2` takes them."
  @spec lines(Path.t(), %{String.t() => non_neg_integer()} | nil) :: [String.t()]
  def lines(root \\ Config.root(), reads \\ nil) do
    bands =
      for {_regex, globs, options} <- Bookkeeping.settings(root).ratchets do
        "  #{Enum.join(globs, ", ")}: #{band_text(options)}, owner #{options[:owner] || "none"}"
      end

    order =
      if reads == nil,
        do: "ordered by size; no session reads were found",
        else: "ordered by size times the sessions that read them"

    docs =
      for over <- root |> docs_over() |> rank(reads),
          do: "  #{over.key}: #{over.size} bytes, row #{over.row}, owner #{over.owner}"

    complexity =
      for finding <- Complexity.findings(root, :all), do: "  #{finding.file}: #{finding.message}"

    ["limits: bands" | bands] ++
      ["limits: docs over their rows, #{order}" | none(docs)] ++
      ["limits: complexity over its rows" | none(complexity)]
  end

  defp none([]), do: ["  none"]
  defp none(lines), do: lines

  defp band_text(options) do
    if options[:debt],
      do: "debt rows, dated",
      else: options |> Bookkeeping.band() |> band_words()
  end

  defp band_words({0, 0}), do: "exact"
  defp band_words({0, floor}), do: "band #{floor}"
  defp band_words({pct, floor}), do: "band #{pct}% or #{floor}"

  @doc "`mix gatehouse.limits`: prints the report."
  def main(_argv, root \\ Config.root()) do
    for line <- lines(root, nil), do: Mix.shell().info(line)
    :ok
  end
end
