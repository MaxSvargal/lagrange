defmodule Gatehouse.Tests.Golden do
  @moduledoc """
  Compares a generator's `path => contents` with its golden file (`platform/FR-098`).
  `GOLDEN_RECORD=1` writes the file instead. One file holds a run's whole output,
  so no recorded module or test is compiled, formatted or run.
  """

  @rule "=== "

  @doc "Raises naming each path of `files` that differs from what `name` recorded under `root`."
  def check(name, files, root) do
    path = Path.join(root, name <> ".golden")
    actual = render(files)

    if System.get_env("GOLDEN_RECORD") == "1" do
      File.mkdir_p!(root)
      File.write!(path, actual)
    else
      recorded = path |> File.read!() |> parse()
      got = parse(actual)
      differ = for key <- Map.keys(Map.merge(recorded, got)), recorded[key] != got[key], do: key

      if differ != [],
        do: ExUnit.Assertions.flunk("#{name}: differs from its golden file at #{inspect(differ)}")
    end
  end

  defp render(files) do
    files
    |> Enum.sort()
    |> Enum.map_join(fn {path, source} -> @rule <> path <> "\n" <> source <> "\n" end)
  end

  defp parse(golden) do
    ("\n" <> golden)
    |> String.split("\n" <> @rule, trim: true)
    |> Map.new(fn entry ->
      [path, source] = String.split(entry, "\n", parts: 2)
      {path, source}
    end)
  end
end
