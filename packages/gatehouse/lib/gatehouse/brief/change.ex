defmodule Gatehouse.Brief.Change do
  @moduledoc """
  A lane's brief, read from its change (`testing/FR-1036`): the contexts
  whose files the change's `tasks.md` and the Impact section of its
  `proposal.md` name, the `Gatehouse.Brief` of each, the rule paragraphs of
  the docs whose front matter `paths:` globs hold one of those contexts'
  files, and the gate verdict format. It prints nothing about other
  contexts and writes no file.

  A path maps to the context whose lib or test directory (or file) it sits
  in, under one of the `brief:` section's `trees:`; a file directly in a
  tree's lib directory is the namespace context's.
  """

  alias Gatehouse.{Brief, DocRules, Glob, Verdicts}

  @path ~r"(?<![\w./-])[\w.-]+(?:/[\w.*{},-]+)+"

  @doc """
  The brief of change `id` under the settings' root as text, or
  `{:error, message}` naming the open changes when there is no such change.
  """
  @spec text(String.t(), keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def text(id, settings) do
    changes = Path.join([settings[:root], openspec_root(settings), "changes"])
    dir = Path.join(changes, id)

    if File.dir?(dir) do
      declaration =
        Keyword.get_lazy(settings, :declaration, fn -> Brief.declaration(settings) end)

      settings = Keyword.put(settings, :declaration, declaration)
      names = Map.keys(declaration)

      named =
        for path <- paths(dir), context = context(path, settings, names), do: {path, context}

      contexts = named |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> Enum.sort()
      {:ok, render(id, contexts, Enum.map(named, &elem(&1, 0)), settings)}
    else
      {:error, "no change `#{id}`; open changes: #{Enum.join(open(changes), ", ")}"}
    end
  end

  defp openspec_root(settings),
    do: Keyword.get(settings[:config] || [], :openspec, [])[:root] || "openspec"

  defp open(changes) do
    for name <- Enum.sort(File.ls!(changes)),
        name != "archive",
        File.dir?(Path.join(changes, name)),
        do: name
  end

  # The paths a change directory's `tasks.md` and its proposal's Impact section name.
  defp paths(dir) do
    tasks = read(Path.join(dir, "tasks.md"))
    impact = dir |> Path.join("proposal.md") |> read() |> impact()

    for [path] <- Regex.scan(@path, tasks <> "\n" <> impact),
        uniq: true,
        do: String.trim_trailing(path, ".")
  end

  defp read(path) do
    case File.read(path) do
      {:ok, text} -> text
      {:error, _} -> ""
    end
  end

  defp impact(proposal) do
    proposal
    |> String.split(~r/^(?=## )/m)
    |> Enum.filter(&String.starts_with?(&1, "## Impact"))
    |> Enum.join("\n")
  end

  # The context among `names` whose directory under the settings' trees holds `path`, or nil.
  defp context(path, settings, names) do
    Enum.find_value(settings[:trees], fn {app, lib} ->
      tests = Path.join(app, settings[:tests])

      cond do
        String.starts_with?(path, lib <> "/") ->
          path |> String.replace_prefix(lib <> "/", "") |> segment(".ex") |> name(names, settings)

        String.starts_with?(path, tests <> "/") ->
          path
          |> String.replace_prefix(tests <> "/", "")
          |> segment("_test.exs")
          |> name(names, settings)

        true ->
          nil
      end
    end)
  end

  defp segment(rest, suffix) do
    case Path.split(rest) do
      [file] -> {:file, String.replace_suffix(file, suffix, "")}
      [dir | _] -> {:dir, dir}
    end
  end

  defp name({kind, segment}, names, settings) do
    context = Macro.camelize(segment)
    namespace = inspect(settings[:namespace])

    cond do
      context in names -> context
      kind == :file and namespace in names -> namespace
      true -> nil
    end
  end

  defp render(id, [], _paths, settings) do
    trees = Enum.map_join(settings[:trees], ", ", &elem(&1, 1))
    "#{id} names no path under a declared context (#{trees}).\n\n" <> verdicts()
  end

  defp render(id, contexts, paths, settings) do
    names = Map.keys(settings[:declaration])

    briefs =
      for context <- contexts,
          {:ok, brief} <- [Brief.brief(context, settings)],
          do: Brief.to_text(brief, settings)

    files = Enum.uniq(paths ++ Enum.flat_map(contexts, &Brief.files(settings, &1, names)))

    "Brief for #{id}: #{Enum.join(contexts, ", ")}\n\n" <>
      Enum.join(briefs, "\n") <> "\n" <> rules(settings[:root], files) <> verdicts()
  end

  defp rules(root, files) do
    lines =
      for doc <- DocRules.paths(root),
          text = File.read!(Path.join(root, doc)),
          globs = front_paths(text),
          globs != [],
          Enum.any?(files, &Glob.match?(globs, &1)),
          block <- DocRules.rules(text),
          do: "  #{doc}:#{block.line}: #{block.text}"

    case lines do
      [] -> ""
      lines -> "Rules on these paths:\n" <> Enum.join(lines, "\n") <> "\n\n"
    end
  end

  # The `paths:` globs of a markdown text's front matter, `[]` when it has none.
  defp front_paths(text) do
    with [_, front] <- Regex.run(~r/\A---\n(.*?)\n---\n/s, text),
         [_, inline, items] <- Regex.run(~r/^paths:[ \t]*(.*)\n?((?:[ \t]+-.*\n?)*)/m, front) do
      inline
      |> String.trim()
      |> String.trim_leading("[")
      |> String.trim_trailing("]")
      |> String.split(",")
      |> Enum.concat(
        for line <- String.split(items, "\n"), do: String.replace(line, ~r/^\s*-/, "")
      )
      |> Enum.map(&(&1 |> String.trim() |> String.trim("\"") |> String.trim("'")))
      |> Enum.reject(&(&1 == ""))
    else
      _ -> []
    end
  end

  defp verdicts do
    example =
      Verdicts.describe(%{
        "gate" => "precommit",
        "status" => "failed",
        "tree" => "<tree>",
        "failed" => [%{"step" => "<step>", "finding" => "<first finding>"}]
      })

    """
    Gate verdicts: a commit's precommit gate runs after the commit and appends
    one JSON row per tree hash to <git-common-dir>/gatehouse/verdicts.jsonl.
    A red verdict reads:
    #{example |> String.split("\n") |> Enum.map_join("\n", &("  " <> &1))}
    A commit on top of a red verdict is refused: fix the findings and run
    `git commit --amend`. `mix gatehouse.handback` ends the lane.
    """
  end
end
