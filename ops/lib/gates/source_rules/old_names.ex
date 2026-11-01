defmodule Ops.Gates.SourceRules.OldNames do
  @moduledoc "No tracked line says `axonn` unless it is in a CHANGELOG, an OpenSpec change, or a row of `ops/baselines/old_names.tsv` covers it (`testing/FR-309`), and every row covers a line (`testing/FR-919`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @allowlist "ops/baselines/old_names.tsv"
  @globs ["**"]
  @skip ~r{(^|/)(_build|deps|node_modules|tmp|cover)/|(^|/)CHANGELOG[^/]*$|^openspec/changes/}
  @old ~r/axonn/i
  @starter ~r{/priv/templates/starter/}
  @window_ends ~D[2026-12-31]
  @message "names `axonn`: name it after the product (`Lagrange.Config.product_slug/0`) or `lagrange`/`LAGRANGE_` " <>
             "(reading the old name until #{@window_ends}), " <>
             "or add a `glob<TAB>regex<TAB>reason` row to #{@allowlist} (`testing/FR-309`)"

  @impl true
  def rules do
    [
      rule("old_names", &check/1),
      rule("old_names_rows", &stale/1),
      rule("old_names_window", &window/1)
    ]
  end

  @doc "The rows a rename window holds open, once `today` is past its end."
  def window(root, today \\ Date.utc_today()) do
    for %{line: line, glob: glob, reason: reason} <- rows(root),
        Date.after?(today, @window_ends),
        String.starts_with?(reason, "window"),
        do: %{
          file: @allowlist,
          line: line,
          message:
            "the window for `#{glob}` ended on #{@window_ends}: drop the old name and this row"
        }
  end

  defp check(root) do
    rows = rows(root)

    for rel <- files(root),
        patterns =
          for(
            %{paths: paths, pattern: pattern} <- rows,
            Regex.match?(paths, rel),
            not Regex.match?(@starter, rel),
            do: pattern
          ),
        line <-
          lines(
            root,
            rel,
            {"old_names", Enum.map(patterns, & &1.source)},
            &uncovered(&1, patterns)
          ),
        do: %{file: rel, line: line, message: @message}
  end

  defp stale(root) do
    named =
      for rel <- files(root), said = lines(root, rel, "old_names_said", &said/1), do: {rel, said}

    for %{line: line, glob: glob, paths: paths, pattern: pattern} <- rows(root),
        not Enum.any?(named, fn {rel, said} ->
          said != [] and Regex.match?(paths, rel) and Enum.any?(said, &Regex.match?(pattern, &1))
        end),
        do: %{
          file: @allowlist,
          line: line,
          message: "the row for `#{glob}` covers no line: delete it (`testing/FR-919`)"
        }
  end

  defp files(root) do
    for rel <- listed(root, @globs, excluded: true),
        rel != @allowlist,
        not Regex.match?(@skip, rel),
        do: rel
  end

  defp rows(root) do
    case File.read(Path.join(root, @allowlist)) do
      {:ok, text} ->
        for {line, n} <- text |> String.split("\n") |> Enum.with_index(1),
            line != "",
            not String.starts_with?(line, "#"),
            [glob, pattern, reason] <- [String.split(line, "\t", parts: 3)],
            do: %{
              line: n,
              glob: glob,
              paths: Gatehouse.Glob.to_regex(glob),
              pattern: Regex.compile!(pattern),
              reason: reason
            }

      {:error, _} ->
        []
    end
  end

  defp said(source) do
    if String.valid?(source),
      do: source |> String.split("\n") |> Enum.filter(&Regex.match?(@old, &1)),
      else: []
  end

  defp uncovered(source, patterns) do
    if String.valid?(source) do
      for {text, n} <- source |> String.split("\n") |> Enum.with_index(1),
          Regex.match?(@old, text),
          not Enum.any?(patterns, &Regex.match?(&1, text)),
          do: n
    else
      []
    end
  end
end
