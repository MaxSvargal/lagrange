defmodule Mix.Tasks.Gatehouse.Config do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints every .gatehouse.exs key set and every GATEHOUSE_* knob in force"
  @moduledoc """
  Prints each `.gatehouse.exs` key the project sets, each environment knob of
  `Gatehouse.Config.knobs/0` with the value in force and its source
  (`environment` or `default`), and every `GATEHOUSE_*` variable set that the
  table does not hold, with the nearest known name. `--json` prints the same
  as data. `KEY --explain` prints one dotted key path's value and its source:
  `file`, or the extension whose `defaults/0` supplies it (`gates/FR-067`).
  It writes nothing and never fails.

      mix gatehouse.config
      mix gatehouse.config --json
      mix gatehouse.config source_rules.owner.module --explain
  """

  use Mix.Task

  alias Gatehouse.Config

  @impl Mix.Task
  def run(argv) do
    Mix.Task.run("compile")
    {opts, args, _invalid} = OptionParser.parse(argv, strict: [json: :boolean, explain: :boolean])

    case {opts[:explain], args} do
      {true, [key | _]} ->
        Mix.shell().info(explain(key))

      _all ->
        rows = rows()

        if opts[:json],
          do: Mix.shell().info(JSON.encode!(rows)),
          else: Enum.each(lines(rows), fn line -> Mix.shell().info(line) end)
    end
  end

  defp explain(key) do
    case Config.explain(key_path(key)) do
      {:ok, value, source} -> "#{key}  #{inspect(value)}  #{source_name(source)}"
      :error -> "#{key}  unset"
    end
  rescue
    error -> "#{key}  #{Exception.message(error)}"
  end

  defp key_path(key), do: key |> String.split(".") |> Enum.map(&String.to_existing_atom/1)

  defp source_name({:extension, module}), do: "extension #{inspect(module)}"
  defp source_name(source), do: source

  defp rows do
    %{"config" => config(), "knobs" => knobs(), "unknown" => unknown()}
  end

  defp config do
    for {key, value} <- file(),
        do: %{"key" => to_string(key), "value" => inspect(value), "source" => source(key)}
  end

  defp source(key) do
    case Config.explain([key]) do
      {:ok, _value, source} -> source_name(source)
      :error -> "file"
    end
  rescue
    _error -> "file"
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
