if !Code.ensure_loaded?(Ops.Layers) do
  Code.require_file("layers.ex", __DIR__)
end

defmodule Ops.FrameworkVocabulary do
  @moduledoc """
  The words of one product counted in framework source, against the ceilings
  in `ops/baselines/framework_vocabulary.tsv` (`platform/FR-036`).

  Framework source is every `.ex` and `.heex` file `ops/layers.exs` assigns to
  the `:framework` layer. A word counts once per token after identifiers are
  split at underscores and case changes, with its plural. A ceiling only
  falls; a word at zero is forbidden, so any occurrence is over its ceiling.

  Not compiled into any application: readers load this file with
  `Code.require_file/2`.
  """

  @baseline "ops/baselines/framework_vocabulary.tsv"
  @words ~w(lane brief page acceptance capture design environment deploy publish canvas)
  @phrase {"project plan", ["project", "plan"]}
  @header """
  # Words of one product counted in framework source (platform/FR-036). A
  # ceiling only falls; a word at 0 is forbidden. A raise needs a
  # Ratchet-Raise: trailer.
  """

  @doc "The baseline's path, relative to the repository root."
  def baseline_path, do: @baseline

  @doc "The counted words, the phrase included."
  def words, do: @words ++ [elem(@phrase, 0)]

  @doc "The framework files under `root`, relative to it."
  def files(root, declaration) do
    root
    |> Ops.Layers.files()
    |> Enum.filter(&(Ops.Layers.layer(&1, declaration) == :framework))
  end

  @doc "The count of every word in `text`, absent words at zero."
  def count(text) do
    tokens =
      ~r/[A-Za-z]+/
      |> Regex.scan(Regex.replace(~r/([a-z0-9])([A-Z])/, text, "\\1 \\2"))
      |> List.flatten()
      |> Enum.map(&stem(String.downcase(&1)))

    {name, pair} = @phrase
    phrases = tokens |> Enum.chunk_every(2, 1, :discard) |> Enum.count(&(&1 == pair))
    singles = Enum.frequencies(tokens)

    @words
    |> Map.new(&{&1, Map.get(singles, &1, 0)})
    |> Map.put(name, phrases)
  end

  defp stem(token) do
    Enum.find(@words ++ ["project", "plan"], token, fn word ->
      token in [word, word <> "s", word <> "es"]
    end)
  end

  @doc "`{file, counts}` for each framework file under `root` holding a counted word."
  def occurrences(root, declaration) do
    for file <- files(root, declaration),
        counts = count(File.read!(Path.join(root, file))),
        Enum.any?(counts, fn {_word, n} -> n > 0 end),
        do: {file, counts}
  end

  @doc "The total of every word across `occurrences`."
  def total(occurrences) do
    Enum.reduce(occurrences, Map.new(words(), &{&1, 0}), fn {_file, counts}, acc ->
      Map.merge(acc, counts, fn _word, a, b -> a + b end)
    end)
  end

  @doc "The baseline's word rows, `word => ceiling`."
  def read(text), do: text |> rows() |> Map.reject(fn {name, _} -> path?(name) end)

  @doc "The baseline's test-tree rows, `path => ceiling` over every word (`testing/FR-007`)."
  def read_paths(text), do: text |> rows() |> Map.filter(fn {name, _} -> path?(name) end)

  defp rows(text), do: Ops.ContextExports.read_ceilings(text)

  defp path?(name), do: String.contains?(name, "/")

  @doc "The baseline file for `rows`."
  def render(rows) do
    @header <> Enum.map_join(Enum.sort(rows), "", fn {word, n} -> "#{word}\t#{n}\n" end)
  end

  @doc "`baseline` lowered to `counts` wherever the count is lower; no row rises."
  def lowered(baseline, counts) do
    Map.new(baseline, fn {word, ceiling} -> {word, min(ceiling, Map.get(counts, word, 0))} end)
  end

  @doc """
  `{:ok, report}` when no word counts more than its ceiling, else
  `{:error, report}` naming each word over, its new count and the files that
  hold it.
  """
  def verdict(baseline, occurrences) do
    counts = total(occurrences)

    over =
      for {word, n} <- Enum.sort(counts), n > Map.get(baseline, word, 0) do
        files =
          for {file, per_file} <- occurrences,
              per_file[word] > 0,
              do: "    #{file}  #{per_file[word]}\n"

        "  #{word}: #{n}, ceiling #{Map.get(baseline, word, 0)} in #{@baseline}\n" <>
          Enum.join(files)
      end

    case over do
      [] ->
        {:ok, "framework vocabulary: within #{@baseline}"}

      lines ->
        {:error,
         "framework vocabulary over its ceiling (platform/FR-036):\n" <>
           Enum.join(lines) <>
           "describe the process in the framework's terms: run, step, stage, gate, ask, artifact, tool, check"}
    end
  end
end
