defmodule Gatehouse.ChangedFiles do
  @moduledoc """
  The files a piece of work changed, relative to the repository root: every
  path `git diff --name-only <base>` lists, plus every untracked file git does
  not ignore, since `git diff` alone misses new files. Deleted files are
  listed too; a caller that reads files filters them out.
  """
  @moduledoc tier: :public

  @doc "Changed and untracked paths since `base` in the repository holding `dir`, sorted and unique."
  @spec list(String.t(), Path.t()) :: {:ok, [String.t()]} | {:error, String.t()}
  def list(base \\ "HEAD", dir \\ File.cwd!()) do
    with {:ok, root} <- git(["rev-parse", "--show-toplevel"], dir),
         root = String.trim(root),
         {:ok, diff} <- git(["diff", "--name-only", base], root),
         {:ok, new} <- git(["ls-files", "--others", "--exclude-standard"], root) do
      {:ok, (diff <> "\n" <> new) |> String.split("\n", trim: true) |> Enum.uniq() |> Enum.sort()}
    end
  end

  @doc """
  The lines added since `HEAD` in the files of `root` that `pathspecs`
  select, as `{file, [line]}`, a renamed file under its new path, and each
  untracked file as `{file, :all}`; `[]` when git fails.
  """
  @spec added_lines(Path.t(), [String.t()]) :: [{String.t(), [pos_integer()] | :all}]
  def added_lines(root, pathspecs) do
    with {:ok, diff} <- git(["diff", "-U0", "--no-color", "-M", "HEAD", "--" | pathspecs], root),
         {:ok, new} <- git(["ls-files", "--others", "--exclude-standard", "--" | pathspecs], root) do
      hunks(diff) ++ for(file <- String.split(new, "\n", trim: true), do: {file, :all})
    else
      {:error, _} -> []
    end
  end

  defp hunks(diff) do
    {files, _file} =
      diff
      |> String.split("\n")
      |> Enum.reduce({%{}, nil}, fn
        "+++ b/" <> file, {acc, _} ->
          {Map.put_new(acc, file, []), file}

        "+++ " <> _, {acc, _} ->
          {acc, nil}

        "@@ " <> rest, {acc, file} when file != nil ->
          {start, count} =
            case Regex.run(~r/\+(\d+)(?:,(\d+))?/, rest, capture: :all_but_first) do
              [start] -> {String.to_integer(start), 1}
              [start, count] -> {String.to_integer(start), String.to_integer(count)}
            end

          {Map.update!(acc, file, &(Enum.to_list(start..(start + count - 1)//1) ++ &1)), file}

        _line, acc ->
          acc
      end)

    Map.to_list(files)
  end

  @doc "The repository root."
  @spec root() :: String.t()
  def root do
    {:ok, root} = git(["rev-parse", "--show-toplevel"], File.cwd!())
    String.trim(root)
  end

  defp git(args, dir) do
    case System.cmd("git", args, cd: dir, stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      {out, _} -> {:error, "git failed: " <> String.trim(out)}
    end
  end
end
