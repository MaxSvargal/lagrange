defmodule Mix.Tasks.Gatehouse.Config do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints every .gatehouse.exs key set and every GATEHOUSE_* knob in force"
  @moduledoc """
  Prints each `.gatehouse.exs` key the project sets, each environment knob of
  `Gatehouse.Config.knobs/0` with the value in force and its source
  (`environment` or `default`), and every `GATEHOUSE_*` variable set that the
  table does not hold, with the nearest known name. `--json` prints the same
  as data. It writes nothing and never fails.

      mix gatehouse.config
      mix gatehouse.config --json
  """

  use Mix.Task

  alias Gatehouse.Config

  @impl Mix.Task
  def run(argv) do
    Mix.Task.run("compile")
    rows = rows()

    if "--json" in argv,
      do: Mix.shell().info(JSON.encode!(rows)),
      else: Enum.each(lines(rows), fn line -> Mix.shell().info(line) end)
  end

  defp rows do
    %{"config" => config(), "knobs" => knobs(), "unknown" => unknown()}
  end

  defp config do
    for {key, value} <- file(),
        do: %{"key" => to_string(key), "value" => inspect(value), "source" => "file"}
  end

  defp file do
    Config.read()
  rescue
    error -> [config: Exception.message(error)]
  end

  defp knobs do
    for knob <- Config.knobs() do
      case present(Config.env(knob.name)) do
        nil -> row(knob, knob.default, "default")
        value -> row(knob, value, "environment")
      end
    end
  end

  defp row(knob, value, source) do
    %{
      "name" => knob.name,
      "kind" => to_string(knob.kind),
      "value" => value,
      "source" => source,
      "default" => knob.default,
      "doc" => knob.doc
    }
  end

  defp present(""), do: nil
  defp present(value), do: value

  defp unknown do
    known = Enum.map(Config.knobs(), & &1.name)

    (Map.keys(System.get_env()) ++ Map.keys(Config.override(:env) || %{}))
    |> Enum.uniq()
    |> Enum.filter(&(String.starts_with?(&1, "GATEHOUSE_") and &1 not in known))
    |> Enum.sort()
    |> Enum.map(
      &%{
        "name" => &1,
        "nearest" => Enum.max_by(known, fn name -> String.jaro_distance(&1, name) end)
      }
    )
  end

  defp lines(%{"config" => config, "knobs" => knobs, "unknown" => unknown}) do
    ["# .gatehouse.exs"] ++
      Enum.map(config, &"#{&1["key"]}  #{&1["value"]}  #{&1["source"]}") ++
      ["", "# environment"] ++
      Enum.map(knobs, &"#{&1["name"]}  #{&1["value"] || "unset"}  #{&1["source"]}  #{&1["doc"]}") ++
      unknown_lines(unknown)
  end

  defp unknown_lines([]), do: []

  defp unknown_lines(unknown),
    do:
      ["", "# unknown"] ++ Enum.map(unknown, &"#{&1["name"]}  unknown, nearest #{&1["nearest"]}")
end
