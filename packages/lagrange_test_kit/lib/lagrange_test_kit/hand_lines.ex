defmodule LagrangeTestKit.HandLines do
  @moduledoc """
  Hand-written test lines per resource (`testing/FR-1263`). A test file
  counts its lines toward every resource whose module name, last name
  segment in backticks, or code interface function it names; a file that
  names none counts toward `(none)`, and a file that uses a derived suite
  (`Lagrange.Examples.Domain` or `Lagrange.Examples.Matrix`) toward none.
  The counts are pinned in a keyed `hand_lines.ceiling`, one `Resource
  lines` row each, which gatehouse ratchets down: a row rises only with a
  `# change: <id>` tail, and writing only lowers rows or adds new ones.
  """
  @moduledoc tier: :public

  @none "(none)"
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

        case for {key, patterns} <- names, Enum.any?(patterns, &Regex.match?(&1, text)), do: key do
          [] -> Map.update(counts, @none, lines, &(&1 + lines))
          keys -> Enum.reduce(keys, counts, &Map.update(&2, &1, lines, fn n -> n + lines end))
        end
      end
    end)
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

  @doc "Each count above its row in `ceiling`, as `{key, count, row}`."
  @spec over(counts(), String.t()) :: [{String.t(), non_neg_integer(), String.t()}]
  def over(counts, ceiling) do
    rows = rows(ceiling)

    for {key, count} <- Enum.sort(counts),
        {limit, line} <- [Map.get(rows, key)],
        is_integer(limit) and count > limit,
        do: {key, count, line}
  end

  @doc """
  `ceiling` with each row lowered to its count and a row added for each new
  key; a row whose count is above it is kept as it is.
  """
  @spec write(counts(), String.t()) :: String.t()
  def write(counts, ceiling) do
    rows = rows(ceiling)

    lines =
      ceiling
      |> String.split("\n", trim: true)
      |> Enum.map(fn line ->
        with [key | _] <- String.split(line),
             false <- String.starts_with?(line, "#"),
             {limit, _line} <- Map.get(rows, key),
             count when is_integer(count) and count < limit <- Map.get(counts, key, 0) do
          "#{key} #{count}"
        else
          _ -> line
        end
      end)

    added =
      for {key, count} <- Enum.sort(counts), not Map.has_key?(rows, key), do: "#{key} #{count}"

    Enum.join(lines ++ added, "\n") <> "\n"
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
