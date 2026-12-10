defmodule Lagrange.Observability.Catalog do
  @moduledoc """
  Every event the platform emits (`observability/FR-001`): one
  family per declaration, the web experiments' enrolment and goal events
  (`observability/FR-047`), and the hand-written events the configured
  `Telemetry` modules list.
  """
  @moduledoc tier: :internal

  alias Lagrange.Observability.Declarations
  alias Lagrange.Observability.Names

  @span [:start, :stop, :exception]

  @type entry :: %{kind: Names.kind(), prefix: [atom()], target: term(), flow: atom() | nil}

  @doc "Every derived declaration, as a kind, its prefix and what it names."
  @spec entries() :: [entry()]
  def entries do
    all = Declarations.all()

    actions =
      for {domain, resource, action, _module} <- all.actions,
          do: entry(:action, {domain, resource, action})

    flows =
      Enum.flat_map(all.flows, fn flow ->
        [entry(:run, flow.name, flow.name), entry(:edit, flow.name, flow.name)] ++
          Enum.flat_map(flow.steps, fn step ->
            [
              entry(:step, {flow.name, step}, flow.name),
              entry(:model, {flow.name, step}, flow.name)
            ]
          end) ++
          Enum.map(flow.checks, &entry(:check, {flow.name, &1}, flow.name)) ++
          Enum.map(flow.gates, &entry(:gate, {flow.name, &1}, flow.name)) ++
          Enum.map(flow.tools, &entry(:tool, {flow.name, &1}, flow.name))
      end)

    ports =
      for {port, callbacks} <- all.ports,
          callback <- callbacks,
          do: entry(:port, {port, callback})

    actions ++
      flows ++
      ports ++
      Enum.map(all.effects, &entry(:effect, &1)) ++
      Enum.map(all.funnels, &entry(:funnel, &1)) ++
      Enum.map(all.queues, &entry(:queue, &1)) ++
      experiments() ++
      [%{kind: :health, prefix: [:lagrange, :health, :swept], target: :swept, flow: nil}]
  end

  defp experiments do
    declarations =
      :lagrange_web_kit
      |> Lagrange.Config.get_env(LagrangeWeb.Experiments, [])
      |> Keyword.get(:declarations, [])

    if declarations == [], do: [], else: [entry(:experiment, :experiment)]
  end

  defp entry(kind, target, flow \\ nil),
    do: %{kind: kind, prefix: Names.prefix(kind, target), target: target, flow: flow}

  @doc "The events of one entry."
  @spec events(entry()) :: [[atom()]]
  def events(%{kind: kind, prefix: prefix})
      when kind in [:action, :run, :model, :tool, :port, :effect],
      do: Enum.map(@span, &(prefix ++ [&1]))

  def events(%{kind: :step, prefix: prefix}),
    do: Enum.map(@span ++ [:waited, :cost], &(prefix ++ [&1]))

  def events(%{kind: :check, prefix: prefix}), do: [prefix ++ [:verdict]]
  def events(%{kind: :gate, prefix: prefix}), do: [prefix ++ [:answered]]
  def events(%{kind: :edit, prefix: prefix}), do: [prefix ++ [:stop]]
  def events(%{kind: :funnel, prefix: prefix}), do: [prefix]
  def events(%{kind: :queue, prefix: prefix}), do: [prefix]
  def events(%{kind: :health, prefix: prefix}), do: [prefix]
  def events(%{kind: :experiment, prefix: prefix}), do: [prefix ++ [:enrolled], prefix ++ [:goal]]

  @doc """
  The events the platform itself declares: every hand-written one and the
  verification event. Reads no product configuration.
  """
  @spec events() :: [[atom()]]
  def events do
    Enum.uniq([Lagrange.Verification.Runtime.event() | hand_written()])
  end

  @doc "The events of every declaration of the running product."
  @spec derived_events() :: [[atom()]]
  def derived_events, do: Enum.flat_map(entries(), &events/1)

  @doc """
  The hand-written events: each `config :lagrange_observability, :telemetry_modules` module's
  `events/0`, when the module is loaded, and the reporter's own.
  """
  @spec hand_written() :: [[atom()]]
  def hand_written do
    for(module <- modules(), event <- module.events(), do: event) ++
      [
        [:lagrange, :observability, :reporter],
        [:lagrange, :ingest, :batch],
        [:lagrange, :observe, :fold],
        [:lagrange, :observe, :partitions],
        [:lagrange, :observe, :state]
      ]
  end

  @doc "The loaded `config :lagrange_observability, :telemetry_modules` modules."
  @spec modules() :: [module()]
  def modules do
    :lagrange_observability
    |> Lagrange.Config.get_env(:telemetry_modules, [])
    |> Enum.filter(&Code.ensure_loaded?/1)
  end

  @doc """
  Events a library emits under the platform's prefix: names may read back to
  them, but they are not ours to attach to, since Ecto's carries query
  parameters.
  """
  @spec external() :: [[atom()]]
  def external, do: [Lagrange.Resource.repo().config()[:telemetry_prefix] ++ [:query]]
end
