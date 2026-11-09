defmodule Mix.Tasks.LagrangeTestKit.TierTable do
  use Boundary, classify_to: LagrangeTestKit
  @shortdoc "Fails when the doc's tier table differs from the tier registry"

  @moduledoc """
  The tier table in the agent docs is the tier registry, `LagrangeTestKit.Tiers`,
  rendered (`testing/FR-031`). The task reads the table under the header
  `| Tag | Needs | Turned on by | Runs in |` and fails naming each row whose
  cells differ from the registry, each row of a tag the registry does not
  declare, and each declared tier with no row. `--write` rewrites the table
  from the registry, in its order.

      mix lagrange_test_kit.tier_table [--doc docs/agents/testing.md] [--write]
  """
  use Mix.Task

  @header ~r/^\|\s*Tag\s*\|\s*Needs\s*\|\s*Turned on by\s*\|\s*Runs in\s*\|\s*$/
  @row ~r/^\|\s*`:(\w+)`\s*\|[^|]*\|[^|]*\|[^|]*\|[ \t]*$/

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} = OptionParser.parse!(argv, strict: [doc: :string, write: :boolean])
    doc = opts[:doc] || "docs/agents/testing.md"
    tiers = LagrangeTestKit.Tiers.all()
    text = File.read!(doc)

    case {opts[:write], drift(text, tiers)} do
      {true, _drift} ->
        File.write!(doc, write(text, tiers))
        Mix.shell().info("lagrange_test_kit.tier_table: wrote #{doc}")

      {_check, []} ->
        Mix.shell().info("lagrange_test_kit.tier_table: #{doc} matches the registry")

      {_check, drift} ->
        Mix.raise("""
        #{length(drift)} tier row(s) in #{doc} differ from the tier registry:

        #{Enum.join(drift, "\n")}

        A tier is declared once, in LagrangeTestKit.Tiers or the tier file `tests: [tiers:]` names.
        `mix lagrange_test_kit.tier_table --write` writes the rows from it.
        """)
    end
  end

  # Each row of the table in `text` that differs from `tiers`, each undeclared row, and each tier with no row.
  @doc false
  @spec drift(String.t(), [LagrangeTestKit.Tiers.tier()]) :: [String.t()]
  def drift(text, tiers) do
    {_before, body, _after} = split(text)
    rows = for line <- body, [_, tag] <- [Regex.run(@row, line)], do: {tag, line}
    by_tag = Map.new(tiers, &{Atom.to_string(&1.tag), &1})

    differing =
      for {tag, line} <- rows,
          tier = by_tag[tag],
          line != render(tier),
          do: "  :#{tag} -- the row reads\n    #{line}\n  the registry gives\n    #{render(tier)}"

    undeclared =
      for {tag, _line} <- rows,
          not Map.has_key?(by_tag, tag),
          do: "  :#{tag} -- a row with no declared tier"

    missing =
      for tier <- tiers,
          not List.keymember?(rows, Atom.to_string(tier.tag), 0),
          do: "  :#{tier.tag} -- declared with no row"

    differing ++ undeclared ++ missing
  end

  # `text` with the tier table's rows rendered from `tiers`.
  @doc false
  @spec write(String.t(), [LagrangeTestKit.Tiers.tier()]) :: String.t()
  def write(text, tiers) do
    {before, _body, after_it} = split(text)
    Enum.join(before ++ Enum.map(tiers, &render/1) ++ after_it, "\n")
  end

  defp render(tier),
    do: "| `:#{tier.tag}` | #{tier.needs} | #{tier.turned_on} | #{tier.runs_in} |"

  # The lines up to and including the header's separator, the table's rows,
  # and the lines after them.
  defp split(text) do
    lines = String.split(text, "\n")

    case Enum.find_index(lines, &Regex.match?(@header, &1)) do
      nil ->
        Mix.raise(
          "lagrange_test_kit.tier_table: no `| Tag | Needs | Turned on by | Runs in |` table"
        )

      at ->
        {before, rest} = Enum.split(lines, at + 2)
        {body, after_it} = Enum.split_while(rest, &String.starts_with?(&1, "|"))
        {before, body, after_it}
    end
  end
end
