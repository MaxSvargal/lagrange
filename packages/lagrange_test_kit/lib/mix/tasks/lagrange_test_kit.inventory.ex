defmodule Mix.Tasks.LagrangeTestKit.Inventory do
  use Boundary, classify_to: LagrangeTestKit

  @shortdoc "Lists each declaration fact with the checker that covers it, its custom reason, or none"

  @moduledoc """
  Each declaration fact the kits can hold for the resources of the
  project's `ash_domains` (`testing/FR-1268`): the checker that covers it
  with its requirement and mutant, its `custom` reason, or no checker; then
  the count of facts, covered facts and `custom` facts per resource.

      mix lagrange_test_kit.inventory [--domain MyApp.Billing ...]

  It reports and passes until the project sets
  `config :lagrange_test_kit, inventory: :gate`; then a fact with no
  checker and no reason fails it, naming the resource and the fact.
  """
  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: [domain: :keep])

    rows =
      opts
      |> Keyword.get_values(:domain)
      |> Enum.map(&Module.concat([&1]))
      |> domains()
      |> Enum.flat_map(&Ash.Domain.Info.resources/1)
      |> Enum.uniq()
      |> LagrangeTestKit.Kit.inventory()

    rows |> Enum.group_by(& &1.resource) |> Enum.sort() |> Enum.each(&print/1)

    uncovered = Enum.filter(rows, &(&1.status == :uncovered))

    if uncovered != [] and LagrangeTestKit.Config.get_env(:lagrange_test_kit, :inventory) == :gate do
      Mix.raise(
        "inventory: #{length(uncovered)} facts have no checker and no custom reason: " <>
          Enum.map_join(
            uncovered,
            ", ",
            &"#{inspect(&1.resource)} #{&1.kind} #{inspect(&1.name)}"
          )
      )
    end

    :ok
  end

  defp domains([]) do
    apps = Mix.Project.apps_paths() || %{Mix.Project.config()[:app] => "."}

    apps
    |> Map.keys()
    |> Enum.sort()
    |> Enum.flat_map(fn app ->
      _loaded = Application.load(app)
      LagrangeTestKit.Config.get_env(app, :ash_domains, [])
    end)
    |> Enum.uniq()
  end

  defp domains(named), do: named

  defp print({resource, rows}) do
    count = fn status -> Enum.count(rows, &(&1.status == status)) end

    Mix.shell().info(
      "#{inspect(resource)}: #{length(rows)} facts, #{count.(:covered)} covered, #{count.(:custom)} custom"
    )

    Enum.each(rows, &Mix.shell().info("  " <> line(&1)))
  end

  defp line(%{status: :covered} = row),
    do:
      "#{row.kind} #{inspect(row.name)}: #{inspect(row.kit)}##{row.checker} (#{row.requirement}), mutant #{inspect(row.mutant)}"

  defp line(%{status: :custom} = row),
    do: "#{row.kind} #{inspect(row.name)}: custom: #{row.reason}"

  defp line(row), do: "#{row.kind} #{inspect(row.name)}: no checker"
end
