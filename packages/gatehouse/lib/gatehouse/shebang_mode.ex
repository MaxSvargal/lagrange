defmodule Gatehouse.ShebangMode do
  @moduledoc """
  A tracked file that starts with `#!` is committed at mode 100755
  (`testing/FR-1237`). The index gives each file's mode and object, so a file
  made executable in the work tree and not staged still fails; the step reads
  the first two bytes of each 100644 blob. `allow:` globs name paths that keep
  mode 100644 on purpose, such as templates and fixtures. A static step: it runs before the
  test tiers and costs one `git ls-files` and one `git cat-file --batch`.
  """
  @moduledoc tier: :internal

  @doc "`:ok`, or `{:error, message}` naming each script at mode 100644 and the command that sets its mode."
  @spec run(Path.t(), keyword()) :: :ok | {:error, String.t()}
  def run(root \\ Gatehouse.Config.root(), opts \\ []) do
    allow = Keyword.get(opts, :allow, [])

    case System.cmd("git", ["ls-files", "-s", "-z"], cd: root, stderr_to_stdout: true) do
      {out, 0} ->
        out
        |> plain_files()
        |> Enum.reject(fn {_object, path} ->
          Enum.any?(allow, &Gatehouse.Glob.match?(&1, path))
        end)
        |> scripts(root)
        |> report()

      {out, _} ->
        {:error, "git ls-files failed: #{String.trim(out)}"}
    end
  end

  # `{object, path}` of each file at mode 100644.
  defp plain_files(out) do
    for entry <- String.split(out, "\0", trim: true),
        [meta, path] <- [String.split(entry, "\t", parts: 2)],
        ["100644", object, "0"] <- [String.split(meta, " ")],
        do: {object, path}
  end

  defp scripts([], _root), do: []

  defp scripts(files, root) do
    list = Path.join(System.tmp_dir!(), "shebang-#{System.unique_integer([:positive])}")
    File.write!(list, Enum.map(files, fn {object, _path} -> [object, "\n"] end))

    try do
      {out, 0} =
        System.cmd("sh", ["-c", ~s(git cat-file --batch < "$1"), "sh", list],
          cd: root,
          stderr_to_stdout: true
        )

      files
      |> Enum.zip(starts(out, []))
      |> Enum.filter(&match?({_, "#!"}, &1))
      |> Enum.map(&(&1 |> elem(0) |> elem(1)))
    after
      File.rm(list)
    end
  end

  # The first two bytes of each blob in `git cat-file --batch` output:
  # `<object> blob <size>\n<content>\n`.
  defp starts("", acc), do: Enum.reverse(acc)

  defp starts(out, acc) do
    [header, rest] = :binary.split(out, "\n")
    [_object, "blob", size] = String.split(header, " ")
    size = String.to_integer(size)
    <<content::binary-size(^size), "\n", more::binary>> = rest
    starts(more, [binary_part(content, 0, min(2, size)) | acc])
  end

  defp report([]), do: :ok

  defp report(paths) do
    {:error,
     Enum.map_join(
       paths,
       "\n",
       &"#{&1}: starts with `#!` but is committed at mode 100644; run `git update-index --chmod=+x #{&1}`"
     )}
  end
end
