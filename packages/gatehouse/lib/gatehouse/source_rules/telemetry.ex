defmodule Gatehouse.SourceRules.Telemetry do
  @moduledoc """
  Every `:telemetry.execute` call site under the `lib:` globs of
  `source_rules:` in `.gatehouse.exs` names an event its emitting module's
  `events/0` declares (`testing/FR-1048`). Four shapes of event name are read:
  a literal list; a list ending in a variable, checked on its literal prefix
  and length; `@prefix ++ [...]`, resolving the file's own `@prefix [...]`;
  and `@prefix ++ suffix` or a bare 0-arity call, which state no length and
  are skipped.

  The declaring modules are the `telemetry_declared` row of the `seams:`
  file, listed by hand: discovery would pass by construction for a new
  emitter that forgot to declare. They are loaded from the compiled build.
  A declaring module that is not compiled, or whose `events/0` raises, is a
  finding of its own, so the rule reports the same way in every env.
  The files of its `telemetry_derived` row emit families derived at run time
  and are skipped.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [config: 0, files: 2, rule: 2, seam: 2]

  @impl true
  def rules, do: rules(config())

  @doc "The rules over the `source_rules:` section `config`."
  def rules(config), do: [rule("telemetry_declared", &telemetry_declared(&1, config))]

  defp telemetry_declared(root, config) do
    case declared(root, config) do
      {:error, findings} ->
        findings

      {:ok, declared} ->
        for {file, line, name} <- call_sites(root, config),
            name != :skip,
            not declared?(name, declared),
            do: %{
              file: file,
              line: line,
              message:
                "#{inspect(name)} is declared by no events/0 in the telemetry_declared row of #{config[:seams]}; add the event or its module"
            }
    end
  end

  defp declared(root, config) do
    env = if Code.ensure_loaded?(Mix), do: Mix.env(), else: :dev

    for ebin <- Path.wildcard(Path.join(root, "_build/#{env}/lib/*/ebin")),
        live?(ebin),
        do: Code.prepend_path(ebin)

    results = Enum.map(seam(config, "telemetry_declared"), &events(&1, config))

    case for({:error, finding} <- results, do: finding) do
      [] -> {:ok, Enum.flat_map(results, fn {:ok, events} -> events end)}
      findings -> {:error, findings}
    end
  end

  defp events(module, config) do
    if Code.ensure_loaded?(module) and function_exported?(module, :events, 0) do
      try do
        {:ok, module.events()}
      catch
        kind, reason ->
          {:error,
           %{
             file: config[:seams],
             line: nil,
             message:
               "#{inspect(module)}.events/0 raised #{Exception.format_banner(kind, reason)}; it must read no runtime config"
           }}
      end
    else
      {:error,
       %{file: "_build", line: nil, message: "#{inspect(module)} is not compiled; compile first"}}
    end
  end

  defp live?(ebin) do
    if Code.ensure_loaded?(Mix.Project) and Mix.Project.get() do
      app = ebin |> Path.dirname() |> Path.basename()
      apps = [Mix.Project.config()[:app] | Map.keys(Mix.Project.deps_paths())]
      Enum.any?(apps, &(to_string(&1) == app))
    else
      true
    end
  end

  defp call_sites(root, config) do
    derived = seam(config, "telemetry_derived")

    for rel <- files(root, Keyword.get(config, :lib, [])),
        rel not in derived,
        site <- scan(rel, File.read!(Path.join(root, rel))),
        do: site
  end

  defp scan(rel, source) do
    attrs = resolve_attrs(source)

    source
    |> find_call_offsets()
    |> Enum.map(fn {offset, arg_text} ->
      line = source |> binary_part(0, offset) |> String.split("\n") |> length()
      {rel, line, parse_name(arg_text, attrs)}
    end)
  end

  # A literal name matches exactly. A name ending in a variable (represented
  # here as `:_dynamic`) matches any declared event of the same length whose
  # literal prefix agrees. `{:prefix_only, atoms}` (a bracket-free dynamic
  # suffix on a resolved prefix) matches any declared event of at least that
  # length whose own literal prefix agrees -- it states no length of its
  # own, so length cannot be part of the comparison.
  defp declared?(name, declared) do
    Enum.any?(declared, fn candidate -> shape_match?(name, candidate) end)
  end

  defp shape_match?({:prefix_only, prefix}, candidate) when length(candidate) >= length(prefix) do
    prefix
    |> Enum.zip(Enum.take(candidate, length(prefix)))
    |> Enum.all?(fn
      {:_dynamic, _} -> true
      {a, a} -> true
      {_, _} -> false
    end)
  end

  defp shape_match?({:prefix_only, _prefix}, _candidate), do: false

  defp shape_match?(name, candidate) when length(name) == length(candidate) do
    Enum.zip(name, candidate)
    |> Enum.all?(fn
      {:_dynamic, _} -> true
      {a, a} -> true
      {_, _} -> false
    end)
  end

  defp shape_match?(_name, _candidate), do: false

  # Every `@name [ ... atoms ... ]` module-attribute assignment in the file,
  # resolved to its list of atoms -- so `@prefix ++ [...]` can be read as the
  # concrete prefix it is at compile time, not treated as unparseable.
  # Anything that is not a flat list of atom literals (a value built from
  # another attribute, a function call, string interpolation) is left out of
  # the map rather than guessed at, and a call site referencing it falls
  # through to being skipped.
  defp resolve_attrs(source) do
    ~r/^\s*@([a-z_][a-zA-Z0-9_]*)\s+(\[[^\]\n]*\])\s*$/m
    |> Regex.scan(source, capture: :all_but_first)
    |> Enum.reduce(%{}, fn [name, list_text], acc ->
      case parse_name(list_text, %{}) do
        elements when is_list(elements) -> Map.put(acc, name, elements)
        _ -> acc
      end
    end)
  end

  # Every byte offset immediately after "telemetry.execute(", paired with the
  # raw text of the whole argument list (up to the call's matching closing
  # paren, exclusive) so the first argument -- the event-name expression --
  # can be split off below regardless of its shape.
  defp find_call_offsets(source) do
    ~r/:telemetry\.execute\(/
    |> Regex.scan(source, return: :index)
    |> Enum.map(fn [{start, len}] ->
      offset = start + len
      {offset, matching_parens(source, offset)}
    end)
  end

  # `offset` points just past the call's opening "(", already at depth 1.
  # Reads forward to the matching close and returns everything in between.
  defp matching_parens(source, offset) do
    scan_delims(source, offset, byte_size(source), 1, offset, ?(, ?))
  end

  defp scan_delims(source, i, size, _depth, start, _open, _close) when i >= size,
    do: binary_part(source, start, size - start)

  defp scan_delims(source, i, size, depth, start, open, close) do
    case :binary.at(source, i) do
      ^open -> scan_delims(source, i + 1, size, depth + 1, start, open, close)
      ^close when depth == 1 -> binary_part(source, start, i - start)
      ^close -> scan_delims(source, i + 1, size, depth - 1, start, open, close)
      _ -> scan_delims(source, i + 1, size, depth, start, open, close)
    end
  end

  # Splits the argument-list text on its first top-level comma to isolate the
  # event-name expression (the first argument), then classifies its shape.
  defp first_argument(args_text) do
    case split_top_level(args_text, ",") do
      [first | _rest] -> String.trim(first)
      [] -> ""
    end
  end

  # Classifies the event-name expression's raw source text into a name
  # shape. See the moduledoc for the four recognised shapes.
  defp parse_name(args_text, attrs) when is_binary(args_text) and is_map(attrs) do
    args_text |> first_argument() |> parse_expr(attrs)
  end

  defp parse_expr("[" <> _ = text, _attrs) do
    inner = text |> String.trim_leading("[") |> String.trim_trailing("]")

    inner
    |> split_top_level(",")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(fn
      ":" <> _ = atom_literal -> parse_atom(atom_literal)
      _other -> :_dynamic
    end)
  end

  defp parse_expr("@" <> name = text, attrs) do
    case {split_top_level(text, "++"), Map.fetch(attrs, name)} do
      {[_whole], {:ok, elements}} -> elements
      _other -> parse_concat(text, attrs)
    end
  end

  defp parse_expr(text, attrs), do: parse_concat(text, attrs)

  defp parse_concat(text, attrs) do
    case split_top_level(text, "++") do
      [left, right] ->
        left = left |> String.trim() |> String.trim_leading("@")
        right = String.trim(right)

        case {Map.fetch(attrs, left), right} do
          {{:ok, prefix}, "[" <> _} -> prefix ++ parse_expr(right, attrs)
          {{:ok, prefix}, _bare_var} -> {:prefix_only, prefix}
          {:error, _} -> :skip
        end

      _other ->
        skippable? =
          Regex.match?(~r/^[a-z_][a-zA-Z0-9_!?]*(\(\))?$/, text) or text == ""

        if skippable?, do: :skip, else: []
    end
  end

  defp parse_atom(text) do
    text
    |> Code.string_to_quoted()
    |> case do
      {:ok, atom} when is_atom(atom) -> atom
      _ -> :_dynamic
    end
  end

  # Splits on `sep` (any length -- "," or "++") at paren/bracket depth 0, so
  # a nested call like `Keyword.get(opts, :tenant_ref)` inside the list, or
  # a `++` inside a nested list, does not fracture mid-argument.
  defp split_top_level(text, sep) do
    sep_len = byte_size(sep)

    text
    |> to_charlist()
    |> Enum.with_index()
    |> Enum.reduce({[], "", 0, 0}, fn {ch, i}, {parts, current, depth, skip_until} ->
      cond do
        i < skip_until ->
          {parts, current, depth, skip_until}

        depth == 0 and String.slice(text, i, sep_len) == sep ->
          {[current | parts], "", depth, i + sep_len}

        ch in [?(, ?[, ?{] ->
          {parts, current <> <<ch::utf8>>, depth + 1, skip_until}

        ch in [?), ?], ?}] ->
          {parts, current <> <<ch::utf8>>, depth - 1, skip_until}

        true ->
          {parts, current <> <<ch::utf8>>, depth, skip_until}
      end
    end)
    |> then(fn {parts, current, _depth, _skip} -> Enum.reverse([current | parts]) end)
  end
end
