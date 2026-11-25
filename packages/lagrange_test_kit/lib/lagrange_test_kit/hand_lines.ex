defmodule LagrangeTestKit.HandLines do
  @moduledoc """
  Hand-written test lines per resource (`testing/FR-1263`) and the `custom`
  escapes of each inventory declaration (`testing/FR-1272`). A test file
  counts its lines toward every resource whose module name, last name
  segment in backticks, or code interface function it names; a file that
  names none counts toward `(none)`, and a file that uses a derived suite
  (`Lagrange.Examples.Domain` or `Lagrange.Examples.Matrix`) toward none; a
  file that grades a gate tool, naming `Gatehouse` or a Mix task, counts
  toward `gate_tool` alone, which only falls.
  The counts are pinned in a keyed `hand_lines.ceiling`, one `Resource
  lines` row each (`Resource/custom count` for the escapes), which gatehouse
  ratchets down: a row rises only with a `# change:` tail, and writing only
  lowers rows or adds new ones.
  """
  @moduledoc tier: :public

  @none "(none)"
  @gate_tool "gate_tool"
  @custom "/custom"
  @grades ~r/\bGatehouse\.|\bMix\.Tasks\.|\.gatehouse\.exs/
  @change ~r/#\s*change:\s*\S/
  @derived ~r/use\s+Lagrange\.Examples\.(Domain|Matrix)\b/

  @type counts :: %{String.t() => non_neg_integer()}

  @doc "The lines of `files` (`{path, text}`) per resource key, `(none)` included."
  @spec count([module()], [{Path.t(), String.t()}]) :: counts()
  def count(resources, files) do
    names = Map.new(resources, &{inspect(&1), patterns(&1)})

    Enum.reduce(files, %{}, fn {_path, text}, counts ->
      if Regex.match?(@derived, text) do
        counts
      else
        lines =
          text
          |> String.split("\n")
          |> length()
          |> Kernel.-(if String.ends_with?(text, "\n"), do: 1, else: 0)

        text
        |> named(names)
        |> Enum.reduce(counts, &Map.update(&2, &1, lines, fn n -> n + lines end))
      end
    end)
  end

  defp named(text, names) do
    if Regex.match?(@grades, text) do
      [@gate_tool]
    else
      case for {key, patterns} <- names, Enum.any?(patterns, &Regex.match?(&1, text)), do: key do
        [] -> [@none]
        keys -> keys
      end
    end
  end

  @doc "The `custom` escapes of each inventory entry that has any, under its `/custom` key."
  @spec escapes([%{declaration: module(), custom: non_neg_integer()}]) :: counts()
  def escapes(entries) do
    for %{declaration: declaration, custom: count} <- entries,
        count > 0,
        into: %{},
        do: {inspect(declaration) <> @custom, count}
  end

  defp patterns(resource) do
    last = resource |> Module.split() |> List.last()
    full = resource |> inspect() |> Regex.escape()

    functions =
      for name <- interfaces(resource),
          do: ~r/\b#{Regex.escape(Atom.to_string(name))}!?\(/

    [~r/\b#{full}\b/, ~r/`#{Regex.escape(last)}`/ | functions]
  end

  defp interfaces(resource) do
    own = for interface <- Ash.Resource.Info.interfaces(resource), do: interface.name

    domain =
      case Ash.Resource.Info.domain(resource) do
        nil ->
          []

        domain ->
          for %{resource: ^resource, definitions: definitions} <-
                Ash.Domain.Info.resource_references(domain),
              definition <- definitions,
              do: definition.name
      end

    Enum.uniq(own ++ domain)
  end

  @doc """
  Each count above its row in `ceiling`, as `{key, count, row}`, but a row
  whose line carries a `# change:` tail; `gate_tool` rises with none. A
  declaration with a row and no `/custom` row holds 0 escapes.
  """
  @spec over(counts(), String.t()) :: [{String.t(), non_neg_integer(), String.t()}]
  def over(counts, ceiling) do
    rows = rows(ceiling)

    for {key, count} <- Enum.sort(counts),
        {limit, line} <- [row(rows, key)],
        count > limit and not changes?(key, line),
        do: {key, count, line}
  end

  defp row(rows, key) do
    declaration = String.replace_suffix(key, @custom, "")

    cond do
      row = rows[key] -> row
      declaration != key and rows[declaration] != nil -> {0, "#{key} 0"}
      true -> nil
    end
  end

  defp changes?(@gate_tool, _line), do: false
  defp changes?(_key, line), do: Regex.match?(@change, line)

  @doc "`ceiling` with each row below its count and carrying a `# change:` tail raised to it."
  @spec raised(counts(), String.t()) :: String.t()
  def raised(counts, ceiling) do
    edit(ceiling, fn key, limit, line ->
      count = Map.get(counts, key, 0)

      if count > limit and changes?(key, line),
        do: String.replace(line, ~r/\A(\s*\S+\s+)\d+/, "\\g{1}#{count}")
    end)
  end

  @doc """
  `ceiling` with each row lowered to its count and a row added for each new
  key; a row whose count is above it is kept as it is.
  """
  @spec write(counts(), String.t()) :: String.t()
  def write(counts, ceiling) do
    rows = rows(ceiling)

    lowered =
      edit(ceiling, fn key, limit, _line ->
        count = Map.get(counts, key, 0)
        if count < limit, do: "#{key} #{count}"
      end)

    added =
      for {key, count} <- Enum.sort(counts), row(rows, key) == nil, do: "#{key} #{count}\n"

    lowered <> Enum.join(added)
  end

  # `ceiling` with each row line `change` answers replaced.
  defp edit(ceiling, change) do
    rows = rows(ceiling)

    for line <- String.split(ceiling, "\n", trim: true), into: "" do
      [key | _] = String.split(line)

      case not String.starts_with?(line, "#") && rows[key] do
        {limit, _line} -> (change.(key, limit, line) || line) <> "\n"
        _other -> line <> "\n"
      end
    end
  end

  defp rows(ceiling) do
    for line <- String.split(ceiling, "\n"),
        not String.starts_with?(line, "#"),
        [key, value | _] <- [String.split(line)],
        {limit, ""} <- [Integer.parse(value)],
        into: %{},
        do: {key, {limit, line}}
  end
end
