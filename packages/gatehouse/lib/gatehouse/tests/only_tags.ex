defmodule Gatehouse.Tests.OnlyTags do
  @moduledoc """
  The items of a lane a tag filter narrows (`testing/FR-1380`). A base lane
  whose args hold `--only TAG` runs only the tests tagged TAG, so its items
  take only the selected files that can hold one, read from the source
  without running: the file names TAG as an atom or a keyword key (`:TAG`,
  `TAG:`), or a file its closure reaches, other than a test helper, both
  sets a tag (`@moduletag`, `@describetag`, `@tag`) and names TAG, as a case
  template that tags the modules using it does. The read keeps a file when
  unsure, so an item can still select no test; `status/3` then counts the
  item passed with zero tests, never failed.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Tests.Closure, as: TestClosure
  alias Gatehouse.Tests.Settings

  # Tags ExUnit sets on every test: a filter on one of them narrows nothing a source read can see.
  @builtin ~w(async case describe describe_line doctest doctest_data doctest_line file line
              location module registered test test_type)

  @tag_attribute ~r/@(moduletag|describetag|tag)\b/
  @nothing_executed ~r/The --only option was given to "mix test" but no test was executed/

  @doc """
  The tag names `args` filters on with `--only` (`TAG` or `TAG:VALUE`), `[]`
  when it has none or one of them is a tag ExUnit sets on every test.
  """
  @spec tags([String.t()] | {:script, Path.t()}) :: [String.t()]
  def tags(args) when is_list(args) do
    tags =
      for [flag, value] <- Enum.chunk_every(args, 2, 1, :discard),
          flag == "--only",
          do: value |> String.split(":", parts: 2) |> hd()

    if Enum.any?(tags, &(&1 in @builtin)), do: [], else: Enum.uniq(tags)
  end

  def tags(_script), do: []

  @doc """
  `files` (`%{lane => files relative to its app}`) with each lane of `lanes`
  that filters on tags keeping only the files that can hold a test it
  selects. `graph` is called once, when some lane filters, for the graph the
  closures are read from.
  """
  @spec lane_files(map(), [tuple()], (-> TestClosure.Graph.t())) :: map()
  def lane_files(files, lanes, graph) do
    filtered =
      for {name, app_dir, args, _env} <- lanes,
          (tags = tags(args)) != [],
          do: {name, app_dir, tags}

    if filtered == [] or
         Enum.all?(filtered, fn {name, _, _} -> Map.get(files, name, []) == [] end) do
      files
    else
      graph = graph.()
      read = memo_read(graph.root)

      Enum.reduce(filtered, files, fn {name, app_dir, tags}, files ->
        all = Map.get(files, name, [])
        kept = Enum.filter(all, &holds?(graph, Settings.in_app(app_dir, &1), tags, read))

        if kept != all,
          do:
            Mix.shell().info(
              "  #{name}: #{length(kept)} of #{length(all)} selected files can hold a test it selects"
            )

        Map.put(files, name, kept)
      end)
    end
  end

  @doc """
  Whether the test file `test` (relative to the graph's root) can hold a test
  tagged with one of `tags`: it names one, or a file its closure reaches,
  other than a test helper, sets a tag and names one.
  """
  @spec holds?(TestClosure.Graph.t(), String.t(), [String.t()], (String.t() -> String.t() | nil)) ::
          boolean()
  def holds?(graph, test, tags, read \\ nil) do
    read = read || memo_read(graph.root)
    names = names(tags)

    names?(read.(test), names) or
      graph
      |> TestClosure.closure_in(test)
      |> Enum.any?(fn file ->
        file != test and Path.basename(file) != "test_helper.exs" and
          template?(read.(file), names)
      end)
  end

  @doc """
  The status of an item that ended with `status` and wrote `log`: 0 when
  its args filter with `--only`, name test files, and ExUnit exited 1
  saying the filter selected no test of them, else `status`.
  """
  @spec status(term(), [String.t()] | {:script, Path.t()}, Path.t()) :: term()
  def status(1, args, log) when is_list(args) do
    if "--only" in args and Enum.any?(args, &String.ends_with?(&1, ".exs")) and
         nothing_executed?(log),
       do: 0,
       else: 1
  end

  def status(status, _args, _log), do: status

  defp nothing_executed?(log) do
    case File.read(log) do
      {:ok, text} -> Regex.match?(@nothing_executed, text)
      {:error, _} -> false
    end
  end

  defp names(tags) do
    alternatives = Enum.map_join(tags, "|", &Regex.escape/1)
    Regex.compile!("(?<![\\w:])(?::(?:#{alternatives})(?![\\w?!])|(?:#{alternatives}):(?!:))")
  end

  defp names?(nil, _names), do: false
  defp names?(source, names), do: Regex.match?(names, source)

  defp template?(nil, _names), do: false

  defp template?(source, names),
    do: Regex.match?(@tag_attribute, source) and names?(source, names)

  # Each file read once per call, `nil` for a closure entry that is no file.
  defp memo_read(root) do
    table = :ets.new(__MODULE__, [:set, :private])

    fn path ->
      case :ets.lookup(table, path) do
        [{^path, source}] ->
          source

        [] ->
          source =
            case File.read(Path.join(root, path)) do
              {:ok, source} -> source
              {:error, _} -> nil
            end

          :ets.insert(table, {path, source})
          source
      end
    end
  end
end
