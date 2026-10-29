defmodule Ops.Gates.SourceRules.OldNames do
  @moduledoc "No line under `packages/` or `ops/` says `axonn` unless it is in a CHANGELOG or a row of `ops/baselines/old_names.tsv` covers it (`testing/FR-309`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @allowlist "ops/baselines/old_names.tsv"
  @globs ["packages/**/*", "packages/**/.*", "ops/**/*"]
  @skip ~r{(^|/)(_build|deps|node_modules|tmp|cover)/|(^|/)CHANGELOG[^/]*$}
  @old ~r/axonn/i
  @message "names `axonn`: name it `lagrange`/`LAGRANGE_` (reading the old name until 2026-12-31), " <>
             "or add a `glob<TAB>regex<TAB>reason` row to #{@allowlist} (`testing/FR-309`)"

  @impl true
  def rules, do: [rule("old_names", &check/1)]

  defp check(root) do
    rows = rows(root)

    for rel <- files(root, @globs),
        rel != @allowlist,
        not Regex.match?(@skip, rel),
        patterns = for({paths, pattern} <- rows, rel in paths, do: pattern),
        line <-
          lines(
            root,
            rel,
            {"old_names", Enum.map(patterns, & &1.source)},
            &uncovered(&1, patterns)
          ),
        do: %{file: rel, line: line, message: @message}
  end

  defp rows(root) do
    case File.read(Path.join(root, @allowlist)) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            not String.starts_with?(line, "#"),
            [glob, pattern, _reason] <- [String.split(line, "\t", parts: 3)],
            do: {MapSet.new(files(root, glob)), Regex.compile!(pattern)}

      {:error, _} ->
        []
    end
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
