defmodule Gatehouse.MergeDrivers.Append do
  @moduledoc """
  The union of append-only conflicts a landing meets (`landing/FR-005`,
  `landing/FR-006`). A conflict hunk resolves when each side keeps the base's
  lines and only adds lines after them, the base's last line perhaps gaining a
  trailing comma, as a list item does when an item is appended after it: the
  union is the base, then our added lines, then theirs, our last added line
  gaining the comma the list needs. A gettext catalog takes the `po` merge by
  entry (`Gatehouse.MergeDrivers.Po`). Any other conflict, a file added on
  both sides, or a file either side removed stays a conflict.
  """
  @moduledoc tier: :internal

  alias Gatehouse.MergeDrivers
  alias Gatehouse.MergeDrivers.Po

  @doc """
  Resolves every conflicted path of the merge in progress in `dir`: when each
  is a union, writes and stages it and commits the merge, else changes
  nothing and returns the paths left conflicted.
  """
  @spec resolve(Path.t(), [{String.t(), String.t()}]) ::
          {:ok, [String.t()]} | {:conflict, [String.t()]}
  def resolve(dir, env \\ []) do
    {out, _} = git(dir, ["diff", "--name-only", "--diff-filter=U"], env)
    paths = String.split(out, "\n", trim: true)
    merged = Map.new(paths, &{&1, union(dir, &1, env)})

    case for({path, :conflict} <- merged, do: path) do
      [] when paths != [] ->
        for {path, {:ok, text}} <- merged, do: File.write!(Path.join(dir, path), text)
        {_, 0} = git(dir, ["add", "--" | paths], env)
        commit = ["-c", "core.hooksPath=/dev/null", "commit", "-q", "--no-edit"]
        {_, 0} = git(dir, commit, env)
        {:ok, paths}

      left ->
        {:conflict, Enum.sort(left)}
    end
  end

  @doc "The union of the three texts of `path`, or `:conflict`."
  @spec merge(Path.t(), String.t(), String.t(), String.t()) :: {:ok, String.t()} | :conflict
  def merge(path, base, ours, theirs) do
    result =
      if Path.extname(path) in [".po", ".pot"],
        do: Po.merge(base, ours, theirs),
        else: MergeDrivers.merge_file(base, ours, theirs, 7, &pick/1)

    with {:ok, text} <- result, do: {:ok, text}, else: (_ -> :conflict)
  end

  defp union(dir, path, env) do
    stages =
      for stage <- 1..3,
          {text, 0} <- [git(dir, ["show", ":#{stage}:#{path}"], env)],
          do: text

    case stages do
      [base, ours, theirs] -> merge(path, base, ours, theirs)
      _missing -> :conflict
    end
  end

  defp pick([base, ours, theirs]) do
    with {:ok, comma_ours, added_ours} <- appended(base, ours),
         {:ok, comma_theirs, added_theirs} <- appended(base, theirs) do
      comma? = comma_ours or comma_theirs

      {:ok,
       comma(base, comma?) ++ comma(added_ours, comma? and added_theirs != []) ++ added_theirs}
    else
      :error -> :conflict
    end
  end

  defp appended(base, side) do
    cond do
      List.starts_with?(side, base) -> {:ok, false, Enum.drop(side, length(base))}
      List.starts_with?(side, comma(base, true)) -> {:ok, true, Enum.drop(side, length(base))}
      true -> :error
    end
  end

  defp comma([], _comma?), do: []
  defp comma(lines, false), do: lines

  defp comma(lines, true) do
    {init, [last]} = Enum.split(lines, -1)
    last = String.trim_trailing(last)
    if String.ends_with?(last, ","), do: lines, else: init ++ [last <> ","]
  end

  defp git(dir, args, env),
    do: System.cmd("git", ["-C", dir | args], env: env, stderr_to_stdout: true)
end
