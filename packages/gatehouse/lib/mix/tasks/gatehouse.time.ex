defmodule Mix.Tasks.Gatehouse.Time do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Seeds or lowers each suite's time.ceiling from the recorded medians"
  @moduledoc """
  Reads the median of each test file's recorded run times (the durations
  store, `Gatehouse.Tests.Store.durations/2`) and, for each suite with a
  `test.ceiling` (`packages/*` and `ops`), compares it with the suite's
  `time.ceiling` (`testing/FR-1102`).

      mix gatehouse.time            # prints each row and its measured median
      mix gatehouse.time --seed     # adds a row for each file over two seconds
      mix gatehouse.time --write    # lowers the rows whose median fell by a tenth

  `--seed` ends each row it adds with `# change: <id>` (`--change`, default
  the change that introduced the file) and adds `wall:default` from
  `test.ceiling`'s `wall`. `--write` never raises a row. `--root` and
  `--store` name the checkout and the store.
  """
  use Mix.Task

  alias Gatehouse.Tests.{Store, TimeCeiling}

  @seeding_change "make-tests-fast-by-construction"

  @impl Mix.Task
  def run(args) do
    {opts, _rest} =
      OptionParser.parse!(args,
        strict: [seed: :boolean, write: :boolean, change: :string, root: :string, store: :string]
      )

    root = opts[:root] || Gatehouse.Config.root()
    store = opts[:store] || Store.default(root)
    durations = Store.durations(store, :plain)

    for suite <- suites(root) do
      dir = Path.join(root, suite)
      medians = medians(durations, suite)

      cond do
        opts[:seed] -> report(suite, "seeded", TimeCeiling.seed(dir, medians, change(opts)))
        opts[:write] -> report(suite, "lowered", TimeCeiling.write(dir, medians))
        true -> print(suite, dir, medians)
      end
    end

    :ok
  end

  defp change(opts), do: opts[:change] || @seeding_change

  @doc false
  def suites(root) do
    packages =
      case File.ls(Path.join(root, "packages")) do
        {:ok, names} -> Enum.map(Enum.sort(names), &Path.join("packages", &1))
        {:error, _} -> []
      end

    Enum.filter(packages ++ ["ops"], &File.regular?(Path.join([root, &1, "test.ceiling"])))
  end

  @doc false
  def medians(durations, suite) do
    prefix = suite <> "/"

    for {file, ms} <- durations,
        is_integer(ms),
        String.starts_with?(file, prefix),
        into: %{},
        do: {String.replace_prefix(file, prefix, ""), ms}
  end

  defp report(_suite, _verb, {:ok, []}), do: :ok

  defp report(suite, verb, {:ok, keys}) do
    Mix.shell().info("#{suite}/#{TimeCeiling.file_name()}: #{verb} #{Enum.join(keys, ", ")}")
  end

  defp print(suite, dir, medians) do
    for {"median:" <> file, row} <- Enum.sort(TimeCeiling.rows(dir)) do
      Mix.shell().info("#{suite}/#{file}: row #{row} ms, median #{medians[file] || "none"}")
    end

    for message <- TimeCeiling.disagreements(dir), do: Mix.shell().info(message)
  end
end
