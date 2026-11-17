defmodule Gatehouse.OpenSpec.ArchiveBinaries do
  @moduledoc """
  Fails on a binary file under the change archive, and on an
  `evidence/README.md` recovery row whose revision does not hold its path
  (`verification/FR-076`). A file is binary by its extension or a NUL byte in
  its first 8000 bytes.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @extensions ~w(.png .jpg .jpeg .gif .webp .avif .mp4 .webm .mov .zip .gz .tgz .pdf .woff .woff2 .ttf .otf .html .mjs)
  @row ~r/^(\S+)\t([0-9a-f]{40})\t\d+$/

  @impl true
  def findings(root) do
    archive = Path.join(Tree.changes_dir(Gatehouse.OpenSpec.settings(root)[:root]), "archive")

    if File.dir?(Path.join(root, archive)),
      do: binaries(root, archive) ++ unrecoverable(root, archive),
      else: []
  end

  defp binaries(root, archive) do
    for path <- candidates(root, archive), binary?(path) do
      relative = Path.relative_to(path, root)

      change =
        relative |> Path.split() |> Enum.take(length(Path.split(archive)) + 1) |> Path.join()

      %Finding{
        rule: "archive binaries",
        file: relative,
        message:
          "a binary in an archived change; add `#{relative}<TAB><revision>\t<bytes>` to #{change}/evidence/README.md, with the revision that holds it, and delete the file"
      }
    end
  end

  # Every file under the archive, ignored ones included. In a checkout, git
  # lists them and reads their content, and a file it finds text holds no NUL
  # byte, so only the rest are read here (`gates/FR-028`).
  defp candidates(root, archive) do
    case System.cmd("git", ["ls-files", "-z", "--eol", "-c", "-o", "--", archive],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        for entry <- String.split(out, <<0>>, trim: true),
            [info, file] <- [String.split(entry, "\t", parts: 2)],
            [_index, "w/" <> work | _] <- [String.split(info)],
            (work != "lf" and work != "crlf" and work != "mixed" and work != "none") or
              binary_extension?(file),
            path = Path.join(root, file),
            File.regular?(path),
            uniq: true,
            do: path

      _ ->
        for path <- Path.wildcard(Path.join([root, archive, "**"]), match_dot: true),
            File.regular?(path),
            do: path
    end
  end

  defp binary_extension?(path),
    do: Path.extname(path) |> String.downcase() |> Kernel.in(@extensions)

  defp binary?(path) do
    Path.extname(path) |> String.downcase() |> Kernel.in(@extensions) or
      File.open!(path, [:read, :binary], &IO.binread(&1, 8000)) |> nul?()
  end

  defp nul?(chunk) when is_binary(chunk), do: :binary.match(chunk, <<0>>) != :nomatch
  defp nul?(_eof), do: false

  defp unrecoverable(root, archive) do
    rows =
      for readme <- Path.wildcard(Path.join([root, archive, "*/evidence/README.md"])),
          {line, n} <- readme |> File.read!() |> String.split("\n") |> Enum.with_index(1),
          [_, path, revision] <- [Regex.run(@row, line)],
          do: {Path.relative_to(readme, root), n, path, revision}

    case rows do
      [] -> []
      rows -> missing(root, rows)
    end
  end

  defp missing(root, rows) do
    if git?(root) do
      for {readme, n, path, revision} <- rows, not held?(root, revision, path) do
        %Finding{
          rule: "archive binaries",
          file: readme,
          line: n,
          message: "#{revision} does not hold #{path}; name the revision that does"
        }
      end
    else
      []
    end
  end

  defp git?(root),
    do:
      match?({_, 0}, System.cmd("git", ~w(rev-parse --git-dir), cd: root, stderr_to_stdout: true))

  defp held?(root, revision, path),
    do:
      match?(
        {_, 0},
        System.cmd("git", ["cat-file", "-e", "#{revision}:#{path}"],
          cd: root,
          stderr_to_stdout: true
        )
      )
end
