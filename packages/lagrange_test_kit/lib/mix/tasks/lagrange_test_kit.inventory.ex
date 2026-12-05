defmodule Mix.Tasks.LagrangeTestKit.Inventory do
  use Boundary, classify_to: LagrangeTestKit
  @shortdoc "Lists each declaration fact with the kit checker that covers it, or its reason"

  @moduledoc """
  The inventory of coverage (`testing/FR-1268`). For each resource of the
  domains an app of the project names in its `ash_domains`, lists every
  fact its kits (`LagrangeTestKit.Kit`) can hold, the law that covers it,
  the requirement that law grades and its mutant; a fact no law covers is
  `custom` when a kit's escape list gives its reason, else uncovered. Per
  resource it prints the counts of facts, covered and `custom` facts.

      mix lagrange_test_kit.inventory

  It reports and passes until `config :lagrange_test_kit, inventory: :gate`;
  then an uncovered fact fails, naming the resource and the fact.
  """
  use Mix.Task

  alias LagrangeTestKit.Kit

  @requirements ["app.config"]

  @impl Mix.Task
  def run(_args) do
    apps = Mix.Project.apps_paths() || %{Mix.Project.config()[:app] => "."}

    domains = LagrangeTestKit.Config.ash_domains(Map.keys(apps))
    kits = Kit.all()

    rows =
      for domain <- domains,
          resource <- Ash.Domain.Info.resources(domain),
          do: entry(resource, kits)

    Enum.each(rows, &Mix.shell().info(render(&1)))

    uncovered = for row <- rows, {fact, :uncovered} <- row.facts, do: {row.declaration, fact}
    total = Enum.sum_by(rows, &length(&1.facts))

    summary =
      "inventory: #{total} facts, #{total - length(uncovered) - Enum.sum_by(rows, & &1.custom)} covered, " <>
        "#{Enum.sum_by(rows, & &1.custom)} custom, #{length(uncovered)} uncovered"

    if uncovered != [] and LagrangeTestKit.Config.inventory_gate?() do
      Mix.raise(
        summary <>
          "\nFix: cover each with a kit law, or give a custom reason in its kit's escape list:" <>
          Enum.map_join(uncovered, "", fn {resource, fact} ->
            "\n  #{inspect(resource)} #{fact(fact)}"
          end)
      )
    else
      Mix.shell().info(summary)
    end
  end

  @doc false
  def entry(resource, kits) do
    kits = Kit.for_declaration(resource, kits)
    laws = Kit.laws_for(resource, kits)

    escapes =
      Map.new(Enum.flat_map(kits, & &1.custom(resource)), fn {kind, name, why} ->
        {{kind, name}, why}
      end)

    facts =
      for fact <- kits |> Enum.flat_map(& &1.facts(resource)) |> Enum.uniq() do
        {kind, _name} = fact

        cond do
          why = Map.get(escapes, fact) -> {fact, {:custom, why}}
          law = Enum.find(laws, &(kind in Map.get(&1, :covers, []))) -> {fact, {:law, law}}
          true -> {fact, :uncovered}
        end
      end

    %{
      declaration: resource,
      facts: facts,
      covered: Enum.count(facts, &match?({_, {:law, _}}, &1)),
      custom: Enum.count(facts, &match?({_, {:custom, _}}, &1))
    }
  end

  defp render(row) do
    head =
      "#{inspect(row.declaration)}: #{length(row.facts)} facts, #{row.covered} covered, #{row.custom} custom"

    Enum.map_join(row.facts, "", fn
      {fact, {:law, law}} ->
        "\n  #{fact(fact)}  #{law.subject}  #{law.requirement}  mutant: #{inspect(law.mutant)}"

      {fact, {:custom, why}} ->
        "\n  #{fact(fact)}  custom: #{why}"

      {fact, :uncovered} ->
        "\n  #{fact(fact)}  uncovered"
    end)
    |> then(&(head <> &1))
  end

  defp fact({kind, name}), do: "#{kind} #{inspect(name)}"
end
