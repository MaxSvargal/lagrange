defmodule Ops.Gates.SourceRules.OldNames do
  @moduledoc """
  No tracked line says `axonn` unless it is in a CHANGELOG, an OpenSpec change, or a row of
  `ops/baselines/old_names.tsv` covers it (`testing/FR-309`), and every row covers a line
  (`testing/FR-919`). A package outside `lagrange_hosting` names `AXONN_` only under a
  `not a read:` row, and a window row names no variable and, in its `owner` and `until`
  columns, its owner and end date; past that date it fails (`deployment/FR-123`,
  `testing/FR-929`). A row that reaches `packages/` gives a kept kind (`testing/FR-1320`).
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @allowlist "ops/baselines/old_names.tsv"
  @globs ["**"]
  @skip ~r{(^|/)(_build|deps|node_modules|tmp|cover)/|(^|/)CHANGELOG[^/]*$|^openspec/changes/}
  @old ~r/axonn/i
  @starter ~r{/priv/templates/starter/}
  @package_code ~r{^packages/(?!lagrange_hosting/)[^/]+/((lib|config|priv)/|mix\.exs$)}
  @variable ~r/AXONN_/
  @not_a_read "not a read:"
  @package_glob ~r/^(packages\/|\{[^}]*\bpackages\b)/
  @kept ["persisted:", "window:", "generated-app contract:", "upgrade:", @not_a_read, "copyright"]
  @message "names `axonn`: name it after the product (`Lagrange.Config.product_slug/0`) or `lagrange`/`LAGRANGE_`, " <>
             "or add a `glob<TAB>regex<TAB>reason` row to #{@allowlist} (`testing/FR-309`)"
  @read_message "names an `AXONN_` variable: a package reads the `LAGRANGE_` name, or a `#{@not_a_read}` " <>
                  "row in #{@allowlist} says why this line reads nothing (`deployment/FR-123`)"

  @impl true
  def rules do
    [
      rule("old_names", &check/1),
      rule("old_names_read", &reads/1),
      rule("old_names_rows", &stale/1),
      rule("old_names_window", &window/1),
      rule("old_names_window_rows", &window_rows/1),
      rule("old_names_package_rows", &package_rows/1)
    ]
  end

  @doc "The rows a rename window holds open, once `today` is past each row's end date."
  def window(root, today \\ Date.utc_today()) do
    for %{line: line, glob: glob, owner: owner, until: until} <- rows(root),
        {:ok, ends} <- [Date.from_iso8601(until || "")],
        Date.after?(today, ends),
        do: %{
          file: @allowlist,
          line: line,
          message:
            "the window for `#{glob}` of #{owner} ended on #{ends}: drop the old name and this row"
        }
  end

  defp package_rows(root) do
    for %{line: line, glob: glob, reason: reason} <- rows(root),
        Regex.match?(@package_glob, glob),
        not String.starts_with?(reason, @kept),
        do: %{
          file: @allowlist,
          line: line,
          message:
            "the row for `#{glob}` keeps an old name in a package for no kept reason: " <>
              "rename it, or start the reason with one of #{Enum.join(@kept, ", ")} (`testing/FR-1320`)"
        }
  end

  defp window_rows(root) do
    for %{line: line, glob: glob, reason: reason} = row <- rows(root),
        String.starts_with?(reason, "window"),
        problem <- window_row_problems(row),
        do: %{file: @allowlist, line: line, message: "the window row for `#{glob}` #{problem}"}
  end

  defp window_row_problems(%{pattern: pattern, owner: owner, until: until}) do
    [
      Regex.match?(@variable, pattern.source) &&
        "names a variable: a rename holds both names for one deploy, not a window (`deployment/FR-123`)",
      owner == nil && "names no owner: put its change or handle in the `owner` column",
      until == nil && "names no end date: put it in the `until` column",
      (until != nil and match?({:error, _}, Date.from_iso8601(until))) &&
        "ends on `#{until}`, which is not a date"
    ]
    |> Enum.filter(& &1)
  end

  defp reads(root) do
    rows = for row <- rows(root), String.contains?(row.reason, @not_a_read), do: row

    for rel <- files(root),
        Regex.match?(@package_code, rel),
        patterns =
          for(%{paths: paths, pattern: pattern} <- rows, Regex.match?(paths, rel), do: pattern),
        line <-
          lines(
            root,
            rel,
            {"old_names_read", Enum.map(patterns, & &1.source)},
            &uncovered(&1, patterns, @variable)
          ),
        do: %{file: rel, line: line, message: @read_message}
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
            &uncovered(&1, patterns, @old)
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
            [glob, pattern, reason | dates] <- [String.split(line, "\t", parts: 5)],
            [owner, until] = Enum.map(dates ++ [nil, nil], &blank/1) |> Enum.take(2),
            do: %{
              line: n,
              glob: glob,
              paths: Gatehouse.Glob.to_regex(glob),
              pattern: Regex.compile!(pattern),
              reason: reason,
              owner: owner,
              until: until
            }

      {:error, _} ->
        []
    end
  end

  defp blank(nil), do: nil
  defp blank(text), do: if(String.trim(text) == "", do: nil, else: String.trim(text))

  defp said(source) do
    if String.valid?(source),
      do: source |> String.split("\n") |> Enum.filter(&Regex.match?(@old, &1)),
      else: []
  end

  defp uncovered(source, patterns, old) do
    if String.valid?(source) do
      for {text, n} <- source |> String.split("\n") |> Enum.with_index(1),
          Regex.match?(old, text),
          not Enum.any?(patterns, &Regex.match?(&1, text)),
          do: n
    else
      []
    end
  end
end
