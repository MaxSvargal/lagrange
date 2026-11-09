defmodule Ops.LaneTable do
  @moduledoc """
  The local lane worktrees, one row each (`coding-loop/FR-258`): the
  worktrees under the lanes root `Gatehouse.OpenSpec.LaneNew` uses, with
  each one's branch, commits ahead of the local `origin/main`, whether
  `origin/main` holds it, the age of its last commit, its uncommitted
  files and the OpenSpec changes it touches with their `status`. It reads
  only and fetches nothing.
  """

  alias Gatehouse.OpenSpec.LaneNew

  @columns ~w(lane branch ahead merged age dirty changes)a

  @doc "The rows for checkout `root`, with ages counted to `now` (Unix seconds)."
  @spec rows(Path.t(), integer()) :: [map()]
  def rows(root, now \\ System.os_time(:second)) do
    lanes = Path.dirname(LaneNew.default_dir(root, "lane")) <> "/"
    {out, 0} = git(root, ["worktree", "list", "--porcelain"])

    out
    |> String.split("\n\n", trim: true)
    |> Enum.map(&worktree/1)
    |> Enum.filter(&(String.starts_with?(&1.path, lanes) and File.dir?(&1.path)))
    |> Enum.map(&row(&1, now))
  end

  @doc "The rows as a padded text table."
  @spec format([map()]) :: String.t()
  def format(rows) do
    lines = [Enum.map(@columns, &to_string/1) | Enum.map(rows, &cells/1)]

    widths =
      lines
      |> Enum.zip_with(& &1)
      |> Enum.map(fn col -> col |> Enum.map(&String.length/1) |> Enum.max() end)

    Enum.map_join(lines, "\n", fn line ->
      line
      |> Enum.zip(widths)
      |> Enum.map_join("  ", fn {c, w} -> String.pad_trailing(c, w) end)
      |> String.trim_trailing()
    end)
  end

  defp cells(row) do
    changes = Enum.map_join(row.changes, ", ", fn {name, status} -> "#{name} (#{status})" end)

    [
      row.lane,
      row.branch,
      to_string(row.ahead),
      if(row.merged, do: "yes", else: "no"),
      age(row.age),
      to_string(row.dirty),
      if(changes == "", do: "-", else: changes)
    ]
  end

  defp worktree(block) do
    fields =
      for line <- String.split(block, "\n"),
          [k | v] = String.split(line, " ", parts: 2),
          into: %{},
          do: {k, Enum.join(v)}

    %{
      path: fields["worktree"],
      branch: String.replace_prefix(fields["branch"] || "(detached)", "refs/heads/", "")
    }
  end

  defp row(%{path: path, branch: branch}, now) do
    {status, 0} = git(path, ["status", "--porcelain", "--untracked-files=all"])

    {touched, _} =
      git(path, ["diff", "--name-only", "origin/main...HEAD", "--", "openspec/changes"])

    {time, 0} = git(path, ["log", "-1", "--format=%ct"])

    %{
      lane: Path.basename(path),
      branch: branch,
      ahead: count(git(path, ["rev-list", "--count", "origin/main..HEAD"])),
      merged: match?({_, 0}, git(path, ["merge-base", "--is-ancestor", "HEAD", "origin/main"])),
      age: now - String.to_integer(String.trim(time)),
      dirty: status |> String.split("\n", trim: true) |> length(),
      changes: changes(path, status <> "\n" <> touched)
    }
  end

  defp count({out, 0}), do: String.to_integer(String.trim(out))
  defp count(_), do: "?"

  defp changes(path, text) do
    ~r{openspec/changes/([^/\s]+)/}
    |> Regex.scan(text, capture: :all_but_first)
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.reject(&(&1 == "archive"))
    |> Enum.sort()
    |> Enum.map(&{&1, status(Path.join([path, "openspec/changes", &1, ".openspec.yaml"]))})
  end

  defp status(file) do
    with {:ok, text} <- File.read(file),
         [_, status] <- Regex.run(~r/^status:\s*(\S+)/m, text) do
      status
    else
      nil -> "?"
      _ -> "removed"
    end
  end

  defp age(seconds) when seconds < 3600, do: "#{div(max(seconds, 0), 60)}m"
  defp age(seconds) when seconds < 172_800, do: "#{div(seconds, 3600)}h"
  defp age(seconds), do: "#{div(seconds, 86_400)}d"

  defp git(dir, args), do: System.cmd("git", ["-C", dir | args], stderr_to_stdout: true)
end
