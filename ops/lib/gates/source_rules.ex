if !Code.ensure_loaded?(Ops.TestKitPaths), do: Code.require_file("../test_kit_paths.ex", __DIR__)
if !Code.ensure_loaded?(Ops.SourceCache), do: Code.require_file("../source_cache.ex", __DIR__)

defmodule Ops.Gates.SourceRules do
  @moduledoc """
  The rules about source text that tests once read the tree to check, run as
  one gate step (`testing/FR-026`). Each rule module's `rules/0` returns
  `%{name:, check:}` rows; `check` takes the repository root and returns
  `%{file:, line:, message:}` findings.
  """

  @root Path.expand("../../..", __DIR__)
  @lib "{apps,packages}/*/lib/**/*.ex"
  @modules ~w(core web ash_way adapter_readers studio_timers telemetry consumption_rows engine_clock view_internals owner_lookup outside_calls smoke_files journey_waits stage_kills test_hygiene)
  @rules [
    Ops.Gates.SourceRules.Core,
    Ops.Gates.SourceRules.Web,
    Ops.Gates.SourceRules.AshWay,
    Ops.Gates.SourceRules.AdapterReaders,
    Ops.Gates.SourceRules.StudioTimers,
    Ops.Gates.SourceRules.Telemetry,
    Ops.Gates.SourceRules.ConsumptionRows,
    Ops.Gates.SourceRules.EngineClock,
    Ops.Gates.SourceRules.ViewInternals,
    Ops.Gates.SourceRules.OwnerLookup,
    Ops.Gates.SourceRules.OutsideCalls,
    Ops.Gates.SourceRules.SmokeFiles,
    Ops.Gates.SourceRules.JourneyWaits,
    Ops.Gates.SourceRules.StageKills,
    Ops.Gates.SourceRules.TestHygiene
  ]

  @type finding :: %{file: String.t(), line: pos_integer() | nil, message: String.t()}

  @doc "The glob of every app's and package's `lib/` modules."
  def lib, do: @lib

  @doc "Requires the rule modules when they are not loaded."
  def load do
    for name <- @modules,
        module = Module.concat(__MODULE__, Macro.camelize(name)),
        !Code.ensure_loaded?(module),
        do: Code.require_file("source_rules/#{name}.ex", __DIR__)

    :ok
  end

  @doc "Every rule's findings over `root`, each carrying its rule's name."
  def findings(root \\ @root) do
    load()

    for module <- @rules,
        rule <- module.rules(),
        finding <- rule.check.(root),
        do: Map.put(finding, :rule, rule.name)
  end

  @doc "The rule named `name`'s findings over `root`."
  def findings(root, name) do
    load()

    for module <- @rules,
        %{name: ^name} = rule <- module.rules(),
        finding <- rule.check.(root),
        do: finding
  end

  @doc """
  Runs every rule over the repository; prints each reported finding and
  raises naming each other one (`testing/FR-059`).
  """
  def main(_argv) do
    found = findings()
    Ops.SourceCache.save()
    {reported, hard} = Enum.split_with(found, &Map.get(&1, :report, false))

    for f <- reported, do: Mix.shell().info([:yellow, "  reported: " <> describe(f)])

    case hard do
      [] ->
        Mix.shell().info("source_rules: #{length(names())} rules hold")

      hard ->
        Mix.raise(
          "source_rules: #{length(hard)} findings\n" <>
            Enum.map_join(hard, "\n", &("  " <> describe(&1)))
        )
    end
  end

  defp describe(f), do: "#{f.file}#{if f.line, do: ":#{f.line}"}: #{f.rule}: #{f.message}"

  defp names do
    load()
    for module <- @rules, rule <- module.rules(), do: rule.name
  end

  @doc "The paths under `root` matching `globs`, relative to it and sorted."
  def files(root, globs) do
    globs
    |> List.wrap()
    |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.reject(&Ops.TestKitPaths.test_kit?/1)
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc "`matcher`'s lines in the file at `rel`, cached by its content."
  def lines(root, rel, key, matcher) do
    path = Path.join(root, rel)

    if File.regular?(path),
      do: Ops.SourceCache.fetch(__MODULE__, {key, digest()}, path, matcher),
      else: []
  end

  defp digest do
    case :persistent_term.get({__MODULE__, :digest}, nil) do
      nil ->
        digest = :erlang.md5(Enum.map(@rules, & &1.module_info(:md5)))
        :persistent_term.put({__MODULE__, :digest}, digest)
        digest

      digest ->
        digest
    end
  end

  @doc """
  A rule that only the `allowed` files match. `exact: true` also reports an
  allowed file that no longer matches; `skip:` names files not scanned.
  """
  def only_in(name, globs, matcher, allowed, message, opts \\ []) do
    allowed = if is_map(allowed), do: Map.keys(allowed), else: allowed

    check = fn root ->
      scanned = files(root, globs) -- Keyword.get(opts, :skip, [])

      matched =
        for rel <- scanned,
            lines = lines(root, rel, {name, message}, matcher),
            lines != [],
            do: {rel, hd(lines)}

      strays =
        for {rel, line} <- matched,
            rel not in allowed,
            do: %{file: rel, line: line, message: message}

      stale =
        if opts[:exact] do
          names = Enum.map(matched, &elem(&1, 0))

          for rel <- allowed,
              rel not in names,
              do: %{file: rel, line: nil, message: "permitted, but no longer matches; drop it"}
        else
          []
        end

      strays ++ stale
    end

    %{name: name, check: check}
  end

  @doc "A rule that the file at `rel` matches `matcher` exactly `count` times, or at least once."
  def requires(name, rel, matcher, message, count \\ :some) do
    check = fn root ->
      found = length(lines(root, rel, {name, message}, matcher))

      if (count == :some and found > 0) or found == count,
        do: [],
        else: [%{file: rel, line: nil, message: message}]
    end

    %{name: name, check: check}
  end

  @doc "A rule that no file in `globs` matches `matcher`."
  def forbids(name, globs, matcher, message, opts \\ []),
    do: only_in(name, globs, matcher, [], message, opts)

  @doc "A rule whose check is `fun.(root)`."
  def rule(name, fun), do: %{name: name, check: fun}

  @doc "A matcher: the lines containing any of `strings`."
  def text(strings) do
    strings = List.wrap(strings)

    fn source ->
      re_lines(source, Regex.compile!(Enum.map_join(strings, "|", &Regex.escape/1)))
    end
  end

  @doc "A matcher: the lines each match of `regex` starts on."
  def re(regex), do: &re_lines(&1, regex)

  @doc "A matcher: the lines of the AST nodes `pred` holds for; prose is not code."
  def ast(pred) do
    fn source ->
      case Code.string_to_quoted(source, columns: false) do
        {:ok, quoted} ->
          {_, lines} =
            Macro.prewalk(quoted, [], fn node, acc ->
              if pred.(node), do: {node, [line(node) | acc]}, else: {node, acc}
            end)

          lines |> Enum.reverse()

        {:error, _} ->
          []
      end
    end
  end

  @doc "`matcher` over the code of a source: its leading heredoc and its comment lines blanked."
  def code(matcher), do: fn source -> matcher.(code_of(source)) end

  @doc "`matcher` over the text between `from` and `to` (`nil`: the end), or `[1]` when either is missing."
  def section(from, to, matcher) do
    fn source ->
      case cut(source, from, to) do
        {offset, text} -> Enum.map(matcher.(text), &(&1 + offset))
        nil -> [1]
      end
    end
  end

  @doc "The text between `from` and `to` in `source` with its starting line offset, or `nil`."
  def cut(source, from, to) do
    with [before, rest] <- String.split(source, from, parts: 2),
         [text | _] <- if(to, do: String.split(rest, to, parts: 2), else: [rest, ""]),
         true <- to == nil or String.contains?(rest, to) do
      {length(String.split(before, "\n")) - 1, text}
    else
      _ -> nil
    end
  end

  @doc "`source` with its first heredoc and its comment lines blank, line numbers kept."
  def code_of(source) do
    source
    |> String.split(~s("""), parts: 3)
    |> case do
      [before, doc, rest] -> before <> String.duplicate("\n", count_lines(doc) - 1) <> rest
      _ -> source
    end
    |> String.split("\n")
    |> Enum.map(&if(String.starts_with?(String.trim_leading(&1), "#"), do: "", else: &1))
    |> Enum.join("\n")
  end

  defp count_lines(text), do: length(String.split(text, "\n"))

  defp re_lines(source, regex) do
    for [{at, _}] <- Regex.scan(regex, source, return: :index, capture: :first),
        do: count_lines(binary_part(source, 0, at))
  end

  defp line({_, meta, _}) when is_list(meta), do: meta[:line] || 1
  defp line(_), do: 1
end
