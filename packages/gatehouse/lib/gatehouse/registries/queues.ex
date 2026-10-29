defmodule Gatehouse.Registries.Queues do
  @moduledoc """
  Oban queues (`testing/FR-307`): declared by each package's `queues:`
  lists and `queues/0` functions and the repository's config, used by `use Oban.Worker, queue:` and
  AshOban's `queue/1`. A worker on a queue only other packages declare,
  none of them a `kernel:` package, conflicts.

  Settings: `sources:` (default each package's `lib/` and `config/*.exs`)
  and `kernel:`, the package directories whose queues any package may use.
  """
  @behaviour Gatehouse.Registries

  alias Gatehouse.Registries
  alias Gatehouse.Registries.Source

  @impl true
  def name, do: "queues"

  @impl true
  def words, do: {"declared", "used"}

  @impl true
  def declared(context) do
    Registries.group(
      for {file, facts} <- files(context),
          {names, line} <- facts.queues,
          name <- names,
          do: {to_string(name), Registries.at(file, line, context)}
    )
  end

  @impl true
  def used(context) do
    dynamic = Source.dynamic()

    Registries.group(
      for {file, facts} <- files(context),
          {scope, nil, fun, args, line} <- facts.calls,
          queue <- queue(fun, args),
          do:
            {if(queue == dynamic, do: :dynamic, else: to_string(queue)),
             file |> Registries.at(line, context) |> Map.put(:worker, inspect(scope))}
    )
  end

  defp queue(:use, [Oban.Worker, opts]) when is_list(opts),
    do: [Keyword.get(opts, :queue, :default)]

  defp queue(:use, [Oban.Worker, opts]), do: [opts]
  defp queue(:use, [Oban.Worker]), do: [:default]
  defp queue(:queue, [name]) when is_atom(name), do: [name]
  defp queue(_fun, _args), do: []

  @impl true
  def conflicts(context, declared, used) do
    kernel = Keyword.get(context.settings, :kernel, [])

    for {queue, locations} <- Enum.sort(used),
        owners = declared |> Map.get(queue, []) |> Enum.map(& &1.owner) |> Enum.uniq(),
        owners != [] and "." not in owners and not Enum.any?(owners, &(&1 in kernel)),
        at <- locations,
        at.owner not in owners,
        do:
          Registries.row(
            name(),
            "foreign",
            "#{queue} #{at.worker}",
            "#{at.worker} (#{at.owner}) runs on #{queue} at #{Registries.where(at)}, " <>
              "which only #{Enum.join(owners, ", ")} declares"
          )
  end

  defp files(context) do
    default = Enum.flat_map(context.roots, &["#{&1}/lib/**/*.ex", "#{&1}/config/*.exs"])

    Source.files(
      context.root,
      Keyword.get(context.settings, :sources, default ++ ["config/*.exs"])
    )
  end
end
