defmodule Lagrange.Engine.Start do
  @moduledoc """
  Starts a flow from its form (`agents/FR-482`, `agents/FR-484`): the
  fields are cast by `Lagrange.Engine.Fields`, the product's admission hook
  `config :lagrange_engine, Lagrange.Engine.Start, admit: {module, function}`
  answers `:ok` or `{:refuse, reasons}`, and the cast values become the
  run's input. A product without the hook admits every start.
  `estimate/3` prices a start in credits before the person confirms it.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.{Fields, Meter}
  alias Lagrange.Engine.Flow.{Context, Info, Runner, Step}

  @type refusal :: {:invalid, [Fields.error()]} | {:refused, [String.t()]}
  @type estimate :: %{
          low: non_neg_integer(),
          high: non_neg_integer() | nil,
          affordable?: boolean()
        }

  @doc "The run's input for a start of `flow` on `params`, or why it is refused."
  @spec check(module(), map(), Lagrange.Scope.t()) :: {:ok, map()} | {:error, refusal()}
  def check(flow, params, scope) do
    fields = (Info.form(flow) || %{fields: []}).fields
    drop_undeclared(flow, fields, params)

    case Fields.cast(fields, params, scope: scope) do
      {:ok, input} -> admit(scope, flow, input)
      {:error, errors} -> {:error, {:invalid, errors}}
    end
  end

  @doc "Checks a start of `flow` on `params`, then admits its run."
  @spec start(module(), map(), Lagrange.Scope.t()) :: {:ok, Lagrange.Engine.Run.t()} | {:error, term()}
  def start(flow, params, scope) do
    with {:ok, input} <- check(flow, params, scope) do
      Runner.start(flow, input, scope: scope)
    end
  end

  @doc """
  What a run of `flow` on the cast `input` costs, in credits (`agents/FR-484`):
  each step's `estimate/2` times its variants, a map's body times its item
  count, from one to its `max` (`nil`: unbounded) where the input does not fix
  the count, and the dearest arm of a branch. `affordable?` is false when the
  tenant's standing cannot cover `low`.
  """
  @spec estimate(module(), map(), Lagrange.Scope.t()) :: estimate()
  def estimate(flow, input, scope) do
    steps = Info.steps(flow)
    {low, high} = path(steps, List.first(steps), %{"input" => input}, scope, MapSet.new())
    low = credits(low)

    %{low: low, high: high && credits(high), affordable?: affordable?(scope, low)}
  end

  defp path(_steps, nil, _state, _scope, _seen), do: {Decimal.new(0), Decimal.new(0)}

  defp path(steps, step, state, scope, seen) do
    if MapSet.member?(seen, step.name) do
      {Decimal.new(0), Decimal.new(0)}
    else
      seen = MapSet.put(seen, step.name)

      rest =
        case step do
          %Step{kind: :branch} ->
            (Keyword.keys(step.when) ++ [step.else])
            |> Enum.map(&path(steps, named(steps, &1), state, scope, seen))
            |> Enum.reduce(&dearest/2)

          _sequential ->
            path(steps, after_step(steps, step), state, scope, seen)
        end

      add(cost(step, state, scope), rest)
    end
  end

  defp cost(%Step{kind: :map, steps: children} = map, state, scope) do
    {body, _high} =
      Enum.reduce(children, {Decimal.new(0), Decimal.new(0)}, &add(cost(&1, state, scope), &2))

    case map.over do
      {:input, key} -> count(state["input"][to_string(key)], map.max, body)
      _from_a_step -> count(nil, map.max, body)
    end
  end

  defp cost(%Step{executor: {:run, module}} = step, state, scope) do
    if Code.ensure_loaded?(module) and function_exported?(module, :estimate, 2) do
      context = %Context{step: step.name, scope: scope, attempt: 1}
      one = Decimal.mult(module.estimate(state, context), step.variants || 1)
      {one, one}
    else
      {Decimal.new(0), Decimal.new(0)}
    end
  end

  defp cost(_step, _state, _scope), do: {Decimal.new(0), Decimal.new(0)}

  defp count(items, _max, body) when is_list(items),
    do: {Decimal.mult(body, length(items)), Decimal.mult(body, length(items))}

  defp count(_unfixed, max, body), do: {body, max && Decimal.mult(body, max)}

  defp named(steps, name), do: Enum.find(steps, &(&1.name == name))

  defp after_step(steps, %Step{next: next}) when is_atom(next) and next not in [nil, :complete],
    do: named(steps, next)

  defp after_step(_steps, %Step{next: :complete}), do: nil

  defp after_step(steps, step) do
    steps |> Enum.drop_while(&(&1.name != step.name)) |> Enum.at(1)
  end

  defp add({low, high}, {more_low, more_high}),
    do: {Decimal.add(low, more_low), high && more_high && Decimal.add(high, more_high)}

  defp dearest({low, high}, {other_low, other_high}),
    do: {Decimal.max(low, other_low), high && other_high && Decimal.max(high, other_high)}

  defp credits(usd),
    do:
      usd
      |> Decimal.div(Meter.usd_per_credit())
      |> Decimal.round(0, :ceiling)
      |> Decimal.to_integer()

  defp affordable?(scope, low) do
    case Meter.period_standing(scope.tenant.id) do
      {:ok, %{hard_limit?: true}} ->
        false

      {:ok, %{included_credits: included, used_credits: used} = standing}
      when is_integer(included) and is_integer(used) ->
        Meter.paid_plan?(standing[:plan]) or included - used >= low

      _within ->
        true
    end
  end

  defp admit(scope, flow, input) do
    case Lagrange.Config.get_env(:lagrange_engine, __MODULE__, [])[:admit] do
      nil ->
        {:ok, input}

      {module, function} ->
        case apply(module, function, [scope, flow, input]) do
          :ok -> {:ok, input}
          {:refuse, reasons} -> {:error, {:refused, List.wrap(reasons)}}
        end
    end
  end

  defp drop_undeclared(flow, fields, params) do
    names = for field <- fields, do: to_string(field.name)

    case Enum.map(Map.keys(params), &to_string/1) -- names do
      [] ->
        :ok

      dropped ->
        Logger.warning(
          "start of #{inspect(flow)}: dropped keys its form does not declare: " <>
            Enum.join(dropped, ", ")
        )
    end
  end
end
