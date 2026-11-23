defmodule Lagrange.Loop.State.Memory do
  @moduledoc """
  The project facts kept in a person's harness memory, each listed with the
  home it belongs in (`coding-loop/FR-231`). Reads file names and front
  matter only, and moves nothing.
  """
  @moduledoc tier: :internal

  @stays ~w(user feedback)

  @doc """
  One line per memory file under `dir`: `stay NAME (TYPE)`, or `move NAME
  -> HOME: COMMAND` for a `project` file or one whose name holds one of
  `names` (the repository's changes, lanes and branches).
  """
  @spec list(Path.t(), [String.t()]) :: [String.t()]
  def list(dir, names) do
    for path <- Path.wildcard(Path.join(dir, "*.md")) |> Enum.sort(),
        Path.basename(path) != "MEMORY.md" do
      name = Path.basename(path, ".md")
      type = type(path)

      case home(name, type, names) do
        nil -> "stay #{name} (#{type || "untyped"})"
        {home, command} -> "move #{name} -> #{home}: #{command}"
      end
    end
  end

  defp home(_name, type, _names) when type in @stays, do: nil

  defp home(name, type, names) do
    match = Enum.find(names, &String.contains?(name, strip(&1)))

    cond do
      match && String.contains?(name, "lesson") ->
        lesson()

      match && change?(match) ->
        {"spec", "draft or amend the change #{strip(match)}"}

      match ->
        {"ledger plan", "mix lagrange.loop ledger put plan #{match} TEXT"}

      type == "project" and String.contains?(name, "lesson") ->
        lesson()

      type == "project" ->
        {"ledger decision", "mix lagrange.loop ledger put decision #{name} TEXT --data JSON"}

      true ->
        nil
    end
  end

  defp lesson, do: {"lesson", "mix lagrange.lessons add"}
  defp change?(name), do: String.starts_with?(name, "change:")
  defp strip("change:" <> name), do: name
  defp strip(name), do: name

  @doc "The repository's names a memory file may hold: `change:NAME` for each change, and each lane and branch."
  @spec names(Path.t(), [String.t()]) :: [String.t()]
  def names(root, lanes) do
    changes =
      for dir <- Path.wildcard(Path.join(root, "openspec/changes/*")),
          File.dir?(dir),
          Path.basename(dir) != "archive",
          do: "change:" <> Path.basename(dir)

    branches =
      case System.cmd(
             "git",
             ["-C", root, "for-each-ref", "--format=%(refname:short)", "refs/heads"],
             stderr_to_stdout: true
           ) do
        {out, 0} ->
          out |> String.split("\n", trim: true) |> Enum.map(&List.last(String.split(&1, "/")))

        _ ->
          []
      end

    (changes ++ lanes ++ (branches -- ["main", "master"]))
    |> Enum.uniq()
    |> Enum.filter(&(String.length(strip(&1)) >= 4))
  end

  defp type(path) do
    path
    |> File.stream!()
    |> Stream.take(40)
    |> Stream.map(&String.trim_trailing/1)
    |> Enum.reduce_while(:before, fn
      "---", :before -> {:cont, nil}
      _line, :before -> {:halt, nil}
      "---", type -> {:halt, type}
      line, type -> {:cont, type || type_of(line)}
    end)
    |> case do
      :before -> nil
      type -> type
    end
  end

  defp type_of(line) do
    case Regex.run(~r/^\s*type:\s*(\S+)/, line) do
      [_, type] -> type
      nil -> nil
    end
  end
end
