defmodule Gatehouse.Tests.LaneTotals do
  @moduledoc """
  The line a prepush prints as each of its lanes ends (`testing/FR-1291`):
  `lane NAME: T tests, A async modules, S sync modules, W s`. `T` is the
  total of the lane's ExUnit result line, the modules are the lane's test
  files (those its arguments name, else every `test/**/*_test.exs` of its
  directory), async when the file says `async: true`. Only reads: it
  changes no test and fails no gate.

  A full run (`mix gatehouse.lanes` with no arguments) prints that line for
  every lane whatever the gate (`testing/FR-1421`, design D4): a partition
  counts only its own files, by the rule `mix test --partitions` splits them
  (the sorted files dealt out in turn), and adds `(async A s, sync S s)` from
  its ExUnit `Finished in` line. Once every partition of a lane has ended or
  been stopped, one line sums them: `lane NAME: N partitions, T tests, F
  failures, K stopped, sum W s, slowest NAME-XofN X s, fastest NAME-YofN Y s`.
  """
  @moduledoc tier: :internal

  @result ~r/^Result: (?:\d+\/)?(\d+) passed|^(\d+) (?:doctests?, )?(?:propert(?:y|ies), )?tests?, \d+ failures?/m

  @doc """
  Prints the totals line of lane `name` in `app_dir`, run with `args`, whose
  output is in `log` and which took `ms`, when `gate` is `"prepush"`.
  """
  @spec print(
          String.t() | nil,
          String.t(),
          Path.t(),
          [String.t()] | term(),
          Path.t(),
          integer(),
          Path.t()
        ) :: :ok
  def print("prepush", name, app_dir, args, log, ms, root) do
    dir = Path.expand(app_dir, root)
    sources = for file <- files(dir, args), {:ok, text} <- [File.read(file)], do: text
    async = Enum.count(sources, &Regex.match?(~r/\basync:\s*true\b/, &1))

    Mix.shell().info(
      "lane #{name}: #{tests(log)} tests, #{async} async modules, " <>
        "#{length(sources) - async} sync modules, #{div(ms + 500, 1000)} s"
    )
  end

  def print(_gate, _name, _app_dir, _args, _log, _ms, _root), do: :ok

  @typedoc "A partition's totals: its tests, failures and wall milliseconds."
  @type part :: %{tests: non_neg_integer(), failures: non_neg_integer(), ms: integer()}

  @doc """
  Prints a full run's totals line of lane `name` in `app_dir`, run with
  `args` and `env`, whose output is in `log` and which took `ms`, and
  returns its totals for `merge/3` (`testing/FR-1421`).
  """
  @spec full(String.t(), String.t(), [String.t()] | term(), list(), Path.t(), integer(), Path.t()) ::
          part()
  def full(name, app_dir, args, env, log, ms, root) do
    dir = Path.expand(app_dir, root)
    files = dir |> files(args) |> own(partition(args, env))
    sources = for file <- files, {:ok, text} <- [File.read(file)], do: text
    async = Enum.count(sources, &Regex.match?(~r/\basync:\s*true\b/, &1))
    text = read(log)
    {tests, failures} = counts(text)

    Mix.shell().info(
      "lane #{name}: #{tests} tests, #{async} async modules, " <>
        "#{length(sources) - async} sync modules, #{seconds(ms)} s" <> split(text)
    )

    %{tests: tests, failures: failures, ms: ms}
  end

  @doc "A store for `merge/3`, linked to the caller."
  @spec merging() :: pid()
  def merging do
    {:ok, store} = Agent.start_link(fn -> %{} end)
    store
  end

  @doc """
  Keeps partition `name`'s totals, or `:stopped` for one that never ran,
  and prints its lane's line once every partition of the lane is in. A
  lane not split into partitions prints nothing more.
  """
  @spec merge(pid(), String.t(), part() | :stopped) :: :ok
  def merge(store, name, part) do
    with [_, lane, count] <- Regex.run(~r/^(.+)-\d+of(\d+)$/, name) do
      count = String.to_integer(count)

      parts =
        Agent.get_and_update(store, fn lanes ->
          parts = lanes |> Map.get(lane, %{}) |> Map.put(name, part)
          {if(map_size(parts) == count, do: parts), Map.put(lanes, lane, parts)}
        end)

      if parts, do: Mix.shell().info(lane_line(lane, count, parts))
    end

    :ok
  end

  @doc """
  The command that reruns partition lane `args` with `env` alone, in its
  directory: `MIX_TEST_PARTITION=I mix test --partitions N`; nil for a lane
  not split into partitions.
  """
  @spec rerun([String.t()] | term(), list()) :: String.t() | nil
  def rerun(args, env) do
    with {index, count} <- partition(args, env),
         do: "MIX_TEST_PARTITION=#{index} mix test --partitions #{count}"
  end

  defp lane_line(lane, count, parts) do
    ended = for {name, %{} = part} <- parts, do: {name, part}
    sum = fn key -> Enum.sum(for {_name, part} <- ended, do: part[key]) end

    "lane #{lane}: #{count} partitions, #{sum.(:tests)} tests, #{sum.(:failures)} failures, " <>
      "#{count - length(ended)} stopped, sum #{seconds(sum.(:ms))} s" <> extremes(ended)
  end

  defp extremes([]), do: ""

  defp extremes(ended) do
    {slow, slowest} = Enum.max_by(ended, fn {_name, part} -> part.ms end)
    {fast, fastest} = Enum.min_by(ended, fn {_name, part} -> part.ms end)

    ", slowest #{slow} #{seconds(slowest.ms)} s, fastest #{fast} #{seconds(fastest.ms)} s"
  end

  # `{index, count}` of a lane run with `--partitions count` and
  # `MIX_TEST_PARTITION=index`, else nil.
  defp partition(args, env) when is_list(args) do
    with [_, count | _] <- Enum.drop_while(args, &(&1 != "--partitions")),
         {count, ""} when count > 1 <- Integer.parse(count),
         {_, index} when is_binary(index) <- List.keyfind(env, "MIX_TEST_PARTITION", 0),
         {index, ""} when index in 1..count//1 <- Integer.parse(index) do
      {index, count}
    else
      _ -> nil
    end
  end

  defp partition(_args, _env), do: nil

  # The files `mix test --partitions` gives a partition: sorted, then dealt
  # out one to each partition in turn.
  defp own(files, nil), do: files

  defp own(files, {index, count}) do
    for {file, at} <- files |> Enum.sort() |> Enum.with_index(),
        rem(at, count) == index - 1,
        do: file
  end

  @counts ~r/^Result: (?:(\d+)\/)?(\d+) passed|^(\d+) (?:doctests?, )?(?:propert(?:y|ies), )?tests?, (\d+) failures?/m

  # The last result line's tests and failures; a log without one counts none.
  defp counts(text) do
    case Regex.scan(@counts, text, capture: :all_but_first) |> List.last() do
      [passed, total | _] when total != "" ->
        total = String.to_integer(total)
        {total, if(passed == "", do: 0, else: total - String.to_integer(passed))}

      [_, _, tests, failures] ->
        {String.to_integer(tests), String.to_integer(failures)}

      nil ->
        {0, 0}
    end
  end

  @finished ~r/^Finished in [\d.]+ seconds? \((?:[\d.]+s on load, )?([\d.]+)s async, ([\d.]+)s sync\)/m

  defp split(text) do
    case Regex.scan(@finished, text, capture: :all_but_first) |> List.last() do
      [async, sync] -> " (async #{async} s, sync #{sync} s)"
      nil -> ""
    end
  end

  defp read(log) do
    case File.read(log) do
      {:ok, text} -> text
      {:error, _reason} -> ""
    end
  end

  defp seconds(ms), do: div(ms + 500, 1000)

  defp files(dir, args) do
    named =
      if is_list(args),
        do: for(arg <- args, String.ends_with?(arg, "_test.exs"), do: Path.expand(arg, dir)),
        else: []

    if named != [],
      do: named,
      else:
        for(
          file <- Gatehouse.SourceRules.listed(dir, ["test/**/*_test.exs"], excluded: true),
          do: Path.join(dir, file)
        )
  end

  # The last result line's total; a log without one counts 0.
  defp tests(log) do
    with {:ok, text} <- File.read(log),
         [_ | _] = found <- Regex.scan(@result, text, capture: :all_but_first) do
      found |> List.last() |> Enum.reject(&(&1 == "")) |> hd() |> String.to_integer()
    else
      _ -> 0
    end
  end
end
