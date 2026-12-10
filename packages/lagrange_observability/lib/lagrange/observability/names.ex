defmodule Lagrange.Observability.Names do
  @moduledoc """
  Event prefixes and metric names derived from declarations, and the check
  that reads a name back to its declaration (`observability/FR-002`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Observability.Declarations

  @span [:count, :errors, :duration]

  @measures %{
    action: @span,
    run: @span,
    step: @span ++ [:retries, :wait, :cost],
    model: @span ++ [:input_tokens, :output_tokens],
    tool: @span,
    port: @span,
    effect: @span,
    check: [:verdicts],
    gate: [:answers, :ask],
    edit: [:edit_size],
    queue: [:available, :scheduled, :retryable],
    health: [:stuck_runs, :failed_compensations, :effect_delivery_lag],
    funnel: [:count],
    experiment: [:count],
    contract: [:violations]
  }

  @type kind ::
          :action
          | :run
          | :step
          | :check
          | :gate
          | :edit
          | :model
          | :tool
          | :port
          | :effect
          | :funnel
          | :experiment
          | :queue
          | :health
          | :contract
          | :hand_written

  @doc "The measures a kind's metrics take."
  @spec measures(kind()) :: [atom()]
  def measures(kind), do: Map.fetch!(@measures, kind)

  @doc "The event prefix of one declaration."
  @spec prefix(kind(), tuple() | atom()) :: [atom()]
  def prefix(:action, {domain, resource, action}),
    do: [:lagrange, :action, domain, resource, action]

  def prefix(:run, flow), do: [:lagrange, :flow, flow, :run]
  def prefix(:step, {flow, step}), do: [:lagrange, :flow, flow, :step, step]
  def prefix(:check, {flow, check}), do: [:lagrange, :flow, flow, :check, check]
  def prefix(:gate, {flow, gate}), do: [:lagrange, :flow, flow, :gate, gate]
  def prefix(:edit, flow), do: [:lagrange, :flow, flow, :edit]
  def prefix(:model, {flow, step}), do: [:lagrange, :model, flow, step]
  def prefix(:tool, {flow, tool}), do: [:lagrange, :tool, flow, tool]
  def prefix(:port, {port, callback}), do: [:lagrange, :port, port, callback]
  def prefix(:effect, effect), do: [:lagrange, :effect, effect]
  def prefix(:funnel, {funnel, step}), do: [:lagrange, :funnel, funnel, step]
  def prefix(:queue, queue), do: [:lagrange, :queue, queue]
  def prefix(:health, _), do: [:lagrange, :health]
  def prefix(:experiment, _), do: [:lagrange, :experiment]

  @doc "A metric name: the prefix and the measure joined by `.`."
  @spec name([atom()], atom()) :: String.t()
  def name([:lagrange | rest], measure),
    do: Enum.map_join([namespace() | Enum.map(rest ++ [measure], &Atom.to_string/1)], ".", & &1)

  def name(prefix, measure), do: Enum.map_join(prefix ++ [measure], ".", &Atom.to_string/1)

  @doc """
  The first segment of every metric name: `config :lagrange_observability,
  :metric_namespace`, `"lagrange"` by default. Events stay under `:lagrange`.
  """
  @spec namespace() :: String.t()
  def namespace,
    do: Lagrange.Config.get_env(:lagrange_observability, :metric_namespace, "lagrange")

  @doc """
  The declaration `name` reads back to, or why it reads back to none. The
  reason names the segment that failed.
  """
  @spec resolve(String.t()) :: {:ok, %{kind: kind(), measure: String.t()}} | {:error, String.t()}
  def resolve(name) when is_binary(name) do
    namespace = namespace()

    case String.split(name, ".") do
      [^namespace | rest] = parts ->
        case parse(rest, Declarations.index()) do
          {:ok, kind, measure} -> measured(kind, measure)
          {:error, _reason} = error -> hand_written(parts, error)
        end

      [first | _rest] ->
        {:error, "`#{first}` is not under `#{namespace}.`"}
    end
  end

  @doc "`:ok` when every name resolves, else each failing name with its reason."
  @spec check([String.t()]) :: :ok | {:error, [{String.t(), String.t()}]}
  def check(names) do
    case for(name <- names, {:error, reason} <- [resolve(name)], do: {name, reason}) do
      [] -> :ok
      failures -> {:error, failures}
    end
  end

  defp parse(["action", domain, resource, action, measure], index) do
    cond do
      not MapSet.member?(index.domains, domain) ->
        {:error, "domain `#{domain}` is not declared"}

      not MapSet.member?(index.resources, {domain, resource}) ->
        {:error, "resource `#{resource}` is not declared"}

      not MapSet.member?(index.actions, {domain, resource, action}) ->
        {:error, "action `#{action}` is not declared"}

      true ->
        {:ok, :action, measure}
    end
  end

  defp parse(["flow", flow, "run", measure], index),
    do: with({:ok, _flow} <- flow(index, flow), do: {:ok, :run, measure})

  defp parse(["flow", flow, "edit", measure], index),
    do: with({:ok, _flow} <- flow(index, flow), do: {:ok, :edit, measure})

  defp parse(["flow", flow, kind, name, measure], index)
       when kind in ["step", "check", "gate"] do
    field = %{"step" => :steps, "check" => :checks, "gate" => :gates}[kind]

    with {:ok, entry} <- flow(index, flow),
         :ok <- member(Map.fetch!(entry, field), kind, name),
         do: {:ok, String.to_existing_atom(kind), measure}
  end

  defp parse(["model", flow, step, measure], index) do
    with {:ok, entry} <- flow(index, flow),
         :ok <- member(entry.steps, "step", step),
         do: {:ok, :model, measure}
  end

  defp parse(["tool", flow, tool, measure], index) do
    with {:ok, entry} <- flow(index, flow),
         :ok <- member(entry.tools, "tool", tool),
         do: {:ok, :tool, measure}
  end

  defp parse(["port", port, callback, measure], index) do
    case Map.fetch(index.ports, port) do
      {:ok, callbacks} ->
        with :ok <- member(callbacks, "callback", callback), do: {:ok, :port, measure}

      :error ->
        {:error, "port `#{port}` is not declared"}
    end
  end

  defp parse(["effect", effect, measure], index),
    do: with(:ok <- member(index.effects, "effect", effect), do: {:ok, :effect, measure})

  defp parse(["funnel", funnel, step, measure], index) do
    with :ok <- member(index.funnel_names, "funnel", funnel),
         :ok <- member(index.funnels, "funnel step", {funnel, step}),
         do: {:ok, :funnel, measure}
  end

  defp parse(["queue", queue, measure], index),
    do: with(:ok <- member(index.queues, "queue", queue), do: {:ok, :queue, measure})

  defp parse(["health", measure], _index), do: {:ok, :health, measure}

  defp parse(["experiment", event, measure], _index) when event in ["enrolled", "goal"],
    do: {:ok, :experiment, measure}

  defp parse(["contract" | rest], _index) when length(rest) >= 2,
    do: {:ok, :contract, List.last(rest)}

  defp parse([kind | _rest], _index)
       when kind in ~w(action flow model tool port effect funnel queue health contract experiment),
       do: {:error, "`#{kind}` names take a different number of segments"}

  defp parse(_rest, _index), do: {:error, "no declared kind"}

  defp flow(index, name) do
    case Map.fetch(index.flows, name) do
      {:ok, flow} -> {:ok, flow}
      :error -> {:error, "flow `#{name}` is not a registered flow"}
    end
  end

  defp member(set, label, value) do
    if MapSet.member?(set, value),
      do: :ok,
      else: {:error, "#{label} `#{segment(value)}` is not declared"}
  end

  defp segment({_funnel, step}), do: step
  defp segment(value), do: value

  defp measured(kind, measure) do
    if measure in Enum.map(measures(kind), &Atom.to_string/1),
      do: {:ok, %{kind: kind, measure: measure}},
      else: {:error, "measure `#{measure}` is not one of #{kind}'s"}
  end

  defp hand_written(parts, error) do
    {[_namespace | rest] = prefix, [measure]} = Enum.split(parts, -1)
    events = Declarations.index().hand_written

    if MapSet.member?(events, prefix) or MapSet.member?(events, ["lagrange" | rest]),
      do: {:ok, %{kind: :hand_written, measure: measure}},
      else: error
  end
end
