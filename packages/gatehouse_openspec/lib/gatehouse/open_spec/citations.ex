defmodule Gatehouse.OpenSpec.Citations do
  @moduledoc """
  A proposal's citations resolve (`verification/FR-1018`): in each change
  created on or after the day `learn-from-each-incident` was archived,
  every backticked `path:line` of `proposal.md` and `design.md` names a
  path found as written, or by a basename or path ending only one tracked
  file has, and a line inside it. A `repo@sha:path:line` citation is not
  resolved. A Why cites a file, another repository, or the design's `## Evidence`.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Metadata, Tree}

  @citation ~r/`((?:[\w.\/-]+\.[A-Za-z]\w*|(?:[\w.-]+\/)+[\w-]+)):(\d+)(?:-(\d+))?`(?: to `:(\d+)`)?/
  @remote ~r/`[\w.-]+@[0-9a-f]{7,40}:[^`\s]+:\d+/

  @impl true
  def findings(root), do: findings(root, [])

  @doc false
  @spec findings(Path.t(), keyword()) :: [Finding.t()]
  def findings(root, opts) do
    tree = Tree.load(root, Gatehouse.OpenSpec.settings(root))

    case Keyword.get_lazy(opts, :since, fn -> since(tree) end) do
      nil ->
        []

      since ->
        files = tracked(root)

        for change <- tree.changes,
            covered?(change, since),
            finding <- judge(root, change, files),
            do: finding
    end
  end

  @doc false
  def since(tree, origin \\ "learn-from-each-incident") do
    archived = ~r"/archive/(\d{4}-\d{2}-\d{2})-#{Regex.escape(origin)}/"

    Enum.find_value(tree.archived_deltas, fn {_cap, path, _text} ->
      case Regex.run(archived, path) do
        [_, day] -> Date.from_iso8601!(day)
        nil -> nil
      end
    end)
  end

  @doc false
  def covered?(change, since) do
    case Date.from_iso8601(to_string(Metadata.text(change.metadata, "created"))) do
      {:ok, day} -> Date.compare(day, since) != :lt
      _ -> false
    end
  end

  defp judge(root, change, files) do
    proposal = read(root, change.dir, "proposal.md")
    design = read(root, change.dir, "design.md")

    cited =
      for {name, text} <- [{"proposal.md", proposal}, {"design.md", design}],
          [cite, path | lines] <- Regex.scan(@citation, text),
          message <- [resolve(root, files, path, lines)],
          message != nil,
          do: fail(change, name, "#{cite}: #{message}")

    cited ++ why(change, proposal, design)
  end

  defp resolve(root, files, path, lines) do
    case locate(root, files, path) do
      {:ok, file} ->
        length = lines(Path.join(root, file))
        last = lines |> Enum.reject(&(&1 == "")) |> Enum.map(&String.to_integer/1) |> Enum.max()
        if last > length, do: "#{file} has #{length} lines"

      {:error, message} ->
        message
    end
  end

  defp locate(root, files, path) do
    if path =~ "/" and File.regular?(Path.join(root, path)) do
      {:ok, path}
    else
      case Enum.filter(files, &(&1 == path or String.ends_with?(&1, "/" <> path))) do
        [file] -> {:ok, file}
        [] -> {:error, "no file `#{path}`"}
        many -> {:error, ambiguous(many, path)}
      end
    end
  end

  # A bare root name stays ambiguous (`verification/FR-1018/S2`): it is as
  # often a copy in another repository. The hint names the form that
  # resolves to this repository's root file.
  defp ambiguous(files, path) do
    hint = if path in files, do: " (`./#{path}` for the root one)", else: ""
    "#{length(files)} files end in `#{path}`; give a longer path" <> hint
  end

  defp lines(path) do
    text = File.read!(path)
    count = length(String.split(text, "\n"))
    if String.ends_with?(text, "\n"), do: count - 1, else: count
  end

  defp why(change, proposal, design) do
    body =
      case Regex.run(~r/^## Why\s*\n(.*?)(?=^## |\z)/ms, proposal) do
        [_, body] -> body
        nil -> ""
      end

    cites? = Regex.match?(@citation, body) or Regex.match?(@remote, body)
    evidence? = body =~ "Evidence" and Regex.match?(~r/^## Evidence\b/m, design)

    if cites? or evidence?,
      do: [],
      else: [fail(change, "proposal.md", "the Why cites no file, repository or `## Evidence`")]
  end

  defp read(root, dir, name) do
    case File.read(Path.join([root, dir, name])) do
      {:ok, text} -> text
      _ -> ""
    end
  end

  defp tracked(root) do
    case System.cmd("git", ~w(ls-files --cached --others --exclude-standard),
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} -> String.split(out, "\n", trim: true)
      _ -> []
    end
  end

  defp fail(change, name, message),
    do: %Finding{
      rule: "citations",
      file: Path.join(change.dir, name),
      message: "#{change.id}: #{message}"
    }
end
