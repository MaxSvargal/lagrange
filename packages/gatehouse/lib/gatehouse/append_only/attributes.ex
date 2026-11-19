defmodule Gatehouse.AppendOnly.Attributes do
  @moduledoc """
  Every tracked file a product declares append-only merges by union
  (`verification/FR-1292`): `append_only:` in `.gatehouse.exs` lists the
  logs whose rows are only added, as paths or globs, and
  `git check-attr merge` reads `union` for each tracked file they select.
  Two lanes that each append rows then merge with both kept. A root that
  declares nothing, or is not a git checkout, has nothing to check.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @driver "union"

  @impl true
  def findings(root) do
    globs = Gatehouse.Config.get(:append_only, [], root)

    for path <- uncovered(root, globs) do
      %Finding{
        rule: "append_only",
        file: path,
        message:
          "two lanes that append rows would conflict on it as text: add " <>
            "`#{line(path, globs)}` to .gitattributes"
      }
    end
  end

  # The tracked files under `root` that `globs` select and git would not merge by union.
  defp uncovered(_root, []), do: []

  defp uncovered(root, globs) do
    case System.cmd("git", ["ls-files", "-z", "--" | Enum.map(globs, &(":(glob)" <> &1))],
           cd: root,
           stderr_to_stdout: true
         ) do
      {listing, 0} -> listing |> String.split(<<0>>, trim: true) |> not_union(root)
      {_not_a_checkout, _status} -> []
    end
  end

  defp not_union([], _root), do: []

  defp not_union(paths, root) do
    {out, 0} = System.cmd("git", ["check-attr", "-z", "merge", "--" | paths], cd: root)

    out
    |> String.split(<<0>>, trim: true)
    |> Enum.chunk_every(3)
    |> Enum.reject(fn [_path, _attr, value] -> value == @driver end)
    |> Enum.map(&hd/1)
  end

  defp line(path, globs) do
    globs |> Enum.find(path, &Gatehouse.Glob.match?(&1, path)) |> line()
  end

  defp line(glob), do: "#{String.replace_prefix(glob, "**/", "")} merge=#{@driver}"
end
