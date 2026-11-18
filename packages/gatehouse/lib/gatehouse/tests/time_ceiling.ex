defmodule Gatehouse.Tests.TimeCeiling do
  @moduledoc """
  A suite's `time.ceiling` (`testing/FR-1102`), beside its `test.ceiling`:
  `wall:<tier> <seconds>` for a tier's total run time and `median:<path> <ms>`
  for each test file over two seconds, `<path>` relative to the suite. It is
  a keyed ceiling, so a row rises only with a `# change: <id>` tail. The
  `wall` row of `test.ceiling` stays the source for the default run
  (`testing/FR-014`); `wall:default` agrees with it.
  """
  @moduledoc tier: :internal

  @file_name "time.ceiling"
  @slow_ms 2_000
  @header """
  # Test time budgets of this suite (testing/FR-1102): `wall:<tier> <s>` and
  # `median:<path> <ms>` for each file over two seconds. A row only falls;
  # `mix gatehouse.time --write` lowers it.
  """

  @doc "The file name of a suite's time ceiling."
  @spec file_name() :: String.t()
  def file_name, do: @file_name

  @doc "The suites under `root` with a `test.ceiling`: each `packages/*` entry, then `ops`."
  @spec suites(Path.t()) :: [String.t()]
  def suites(root) do
    packages =
      case File.ls(Path.join(root, "packages")) do
        {:ok, names} -> Enum.map(Enum.sort(names), &Path.join("packages", &1))
        {:error, _} -> []
      end

    Enum.filter(packages ++ ["ops"], &File.regular?(Path.join([root, &1, "test.ceiling"])))
  end

  @doc "`%{key => integer}`, the rows of `dir/time.ceiling`; empty when there is none."
  @spec rows(Path.t()) :: %{String.t() => integer()}
  def rows(dir) do
    case File.read(Path.join(dir, @file_name)) do
      {:ok, text} -> text |> String.split("\n") |> Enum.flat_map(&row/1) |> Map.new()
      {:error, _} -> %{}
    end
  end

  @doc "`%{path => ms}`, the `median:` rows of `dir/time.ceiling`."
  @spec medians(Path.t()) :: %{String.t() => integer()}
  def medians(dir) do
    for {"median:" <> path, ms} <- rows(dir), into: %{}, do: {path, ms}
  end

  @doc """
  Adds, to `dir/time.ceiling`, a `median:` row for each file of `medians`
  (`%{path => ms}`) over two seconds that has none, and a `wall:default` row
  from `test.ceiling`'s `wall` when it has none, each ending in
  `# change: <change>`. A row already there is kept as it is. Returns the
  keys it added.
  """
  @spec seed(Path.t(), %{String.t() => integer()}, String.t()) :: {:ok, [String.t()]}
  def seed(dir, medians, change) do
    have = rows(dir)
    wall = Gatehouse.Tests.SuiteChecks.ceilings(dir)["wall"]

    added =
      Enum.reject(
        if(wall, do: [{"wall:default", wall}], else: []) ++
          for(
            {path, ms} <- Enum.sort(medians),
            ms > @slow_ms,
            do: {"median:" <> path, ms}
          ),
        fn {key, _} -> Map.has_key?(have, key) end
      )

    if added != [] do
      lines =
        Enum.map_join(added, "", fn {key, value} -> "#{key} #{value} # change: #{change}\n" end)

      File.write!(Path.join(dir, @file_name), existing(dir) <> lines)
    end

    {:ok, Enum.map(added, &elem(&1, 0))}
  end

  @doc """
  Lowers each `median:` row of `dir/time.ceiling` whose measured median in
  `medians` fell by a tenth or more to that median. It never raises a row
  and never adds one. Returns the keys it lowered.
  """
  @spec write(Path.t(), %{String.t() => integer()}) :: {:ok, [String.t()]}
  def write(dir, medians) do
    path = Path.join(dir, @file_name)

    case File.read(path) do
      {:ok, text} ->
        {lines, lowered} =
          text
          |> String.split("\n")
          |> Enum.map_reduce([], fn line, lowered ->
            with [{"median:" <> file = key, row}] <- row(line),
                 ms when is_integer(ms) and ms <= row * 0.9 <- medians[file] do
              {String.replace(line, ~r/^(\S+\s+)\d+/, "\\g{1}#{ms}"), [key | lowered]}
            else
              _ -> {line, lowered}
            end
          end)

        if lowered != [], do: File.write!(path, Enum.join(lines, "\n"))
        {:ok, Enum.reverse(lowered)}

      {:error, _} ->
        {:ok, []}
    end
  end

  @doc "A message for a `wall:default` row that differs from `test.ceiling`'s `wall`."
  @spec disagreements(Path.t()) :: [String.t()]
  def disagreements(dir) do
    with {:ok, mine} <- Map.fetch(rows(dir), "wall:default"),
         {:ok, wall} <- Map.fetch(Gatehouse.Tests.SuiteChecks.ceilings(dir), "wall"),
         true <- mine != wall do
      [
        "#{Path.join(dir, @file_name)}: wall:default #{mine} disagrees with test.ceiling's wall #{wall}, which is the source"
      ]
    else
      _ -> []
    end
  end

  defp existing(dir) do
    case File.read(Path.join(dir, @file_name)) do
      {:ok, text} -> if String.ends_with?(text, "\n") or text == "", do: text, else: text <> "\n"
      {:error, _} -> @header
    end
  end

  defp row(line) do
    with body when body != "" <- line |> String.replace(~r/#.*/, "") |> String.trim(),
         [key, value] <- String.split(body),
         {n, ""} <- Integer.parse(value) do
      [{key, n}]
    else
      _ -> []
    end
  end
end
