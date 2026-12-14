defmodule Gatehouse.Tools do
  @moduledoc """
  The executables a gate's steps declare in `tools:`, looked up on `PATH`
  before the first step starts, and the executable a failed step could not
  start, looked up after it ends (`testing/FR-1106`). A missing tool ends the
  run `environment`, kind `tool`. The fix is `mise install` when the root's
  `mise.toml` pins a tool providing the executable (`uvx` comes with `uv`,
  `npx` with `node`), else the step's own fix.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Config, Step}

  @providers %{"uvx" => "uv", "npx" => "node"}

  @doc """
  `[{tool, [step names]}]` for each tool a step of `due` declares and `PATH`
  does not hold, in the order the steps declare them; `[]` when every tool is
  there.
  """
  @spec missing([Step.t()]) :: [{String.t(), [String.t()]}]
  def missing(due) do
    due
    |> Enum.flat_map(fn step -> for tool <- step.tools, do: {tool, step.name} end)
    |> Enum.reject(fn {tool, _name} -> found?(tool) end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.sort_by(fn {tool, _names} -> first_index(due, tool) end)
  end

  defp first_index(steps, tool), do: Enum.find_index(steps, &(tool in &1.tools))

  @doc """
  The executables a failed step's `message` could not start that `PATH` does
  not hold: the name before `: command not found` or after `command not
  found:`, and, beside an `:enoent`, the executable of a `System.cmd/3` or a
  `:spawn_executable` call and each tool `step` declares.
  """
  @spec unstarted(String.t(), Step.t()) :: [String.t()]
  def unstarted(message, %Step{} = step) do
    named =
      Regex.scan(~r/([\w.+-]+): command not found/, message, capture: :all_but_first) ++
        Regex.scan(~r/command not found: ([\w.+-]+)/, message, capture: :all_but_first)

    enoent =
      if String.contains?(message, ":enoent"),
        do:
          Regex.scan(~r/System\.cmd\("([^"]+)"/, message, capture: :all_but_first) ++
            Regex.scan(~r/spawn_executable, ~?c?['"]([^'"]+)['"]/, message,
              capture: :all_but_first
            ) ++ Enum.map(step.tools, &[&1]),
        else: []

    (named ++ enoent)
    |> List.flatten()
    |> Enum.map(&Path.basename/1)
    |> Enum.uniq()
    |> Enum.reject(&found?/1)
  end

  @doc "Whether `tool` is on `PATH` (the `:tool_path` seam in tests)."
  @spec found?(String.t()) :: boolean()
  def found?(tool) do
    case Config.override(:tool_path) do
      nil ->
        System.find_executable(tool) != nil

      path ->
        path
        |> String.split(":", trim: true)
        |> Enum.any?(&executable?(Path.join(&1, tool)))
    end
  end

  defp executable?(file) do
    match?(
      {:ok, %File.Stat{type: :regular, mode: mode}} when Bitwise.band(mode, 0o111) != 0,
      File.stat(file)
    )
  end

  @doc """
  The way out for `tool`, missing for `steps`: `mise install` when `root`'s
  `mise.toml` pins `tool` or the tool providing it, else the first step's own
  fix.
  """
  @spec fix(String.t(), [Step.t()], Path.t()) :: String.t()
  def fix(tool, steps, root) do
    if pinned?(tool, root),
      do: "run `mise install` (mise.toml pins #{Map.get(@providers, tool, tool)})",
      else: steps |> List.first(%Step{name: "", run: nil, fix: nil}) |> own_fix()
  end

  defp own_fix(%Step{fix: nil}), do: "install it on PATH"
  defp own_fix(%Step{fix: fix}), do: Gatehouse.Gates.fix_text(fix)

  @doc "Whether `root`'s `mise.toml` pins `tool` or the tool that provides it."
  @spec pinned?(String.t(), Path.t()) :: boolean()
  def pinned?(tool, root) do
    names = [tool, Map.get(@providers, tool, tool)]

    case File.read(Path.join(root, "mise.toml")) do
      {:ok, text} -> text |> pins() |> Enum.any?(&(&1 in names))
      {:error, _} -> false
    end
  end

  # The last segment of each key under `[tools]`: `npm:@fission-ai/openspec` pins `openspec`.
  defp pins(text) do
    text
    |> String.split(~r/^\[/m)
    |> Enum.filter(&String.starts_with?(&1, "tools]"))
    |> Enum.flat_map(&Regex.scan(~r/^\s*"?([^"=\s]+)"?\s*=/m, &1, capture: :all_but_first))
    |> Enum.map(fn [key] -> key |> String.split(~r/[:\/]/) |> List.last() end)
  end

  @doc "The one line naming each missing tool, the steps that need it and its fix."
  @spec line([{String.t(), [String.t()]}], [Step.t()], Path.t()) :: String.t()
  def line(missing, steps, root) do
    by_name = Map.new(steps, &{&1.name, &1})

    "environment: tool missing on PATH: " <>
      Enum.map_join(missing, "; ", fn {tool, names} ->
        "#{tool}, needed by #{Enum.join(names, ", ")}; " <>
          fix(tool, Enum.map(names, &by_name[&1]), root)
      end)
  end
end
