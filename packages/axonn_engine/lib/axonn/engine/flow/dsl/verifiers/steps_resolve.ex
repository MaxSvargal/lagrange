defmodule Axonn.Engine.Flow.Dsl.Verifiers.StepsResolve do
  @moduledoc """
  A flow's steps resolve (`agents/FR-461`): every `next`, arm, `else` and
  `on_deadline` names a step; a map maps over an earlier step; an action
  step names an action its resource defines; a tool step names a declared
  tool; a pure step declares no `compensate:`; a model option sits only
  on a step the model executor runs; and a step's `requires`, `ensures` and
  `invariant` name a `{module, function}` or a remote capture
  (`verification/FR-002`).
  """
  use Spark.Dsl.Verifier

  alias Axonn.Engine.Flow.Step
  alias Axonn.Engine.Pipeline.Dsl.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, mode) do
    steps = Verifier.get_persisted(dsl, :flow_steps, [])

    if Verifier.get_persisted(dsl, :flow_native?, false) do
      names = MapSet.new(steps, & &1.name)
      tools = MapSet.new(Verifier.get_entities(dsl, [:tools]), & &1.name)

      steps
      |> Enum.with_index()
      |> Enum.flat_map(fn {step, index} ->
        earlier = steps |> Enum.take(index) |> MapSet.new(& &1.name)

        own(dsl, step, names, earlier, {tools, mode}) ++
          Enum.flat_map(step.steps, &body(dsl, &1, {tools, mode}))
      end)
    else
      []
    end
  end

  defp own(dsl, step, names, earlier, known) do
    targets(dsl, step, names) ++ over(dsl, step, earlier) ++ body(dsl, step, known)
  end

  defp targets(dsl, step, names) do
    named =
      [next: step.next, else: step.else, on_deadline: step.on_deadline] ++
        for({_arm, _check} = arm <- step.when || [], do: {:when, elem(arm, 0)})

    for {option, target} <- named,
        target not in [nil, :complete],
        not MapSet.member?(names, target) do
      error(dsl, step, "#{option} names #{inspect(target)}, which is no step of this flow")
    end
  end

  defp over(dsl, %Step{kind: :map, over: {source, _key}} = step, earlier) do
    if MapSet.member?(earlier, source),
      do: [],
      else: [error(dsl, step, "over names #{inspect(source)}, which is no earlier step")]
  end

  defp over(dsl, %Step{kind: :map} = step, _earlier),
    do: [error(dsl, step, "over is {step, key}, not #{inspect(step.over)}")]

  defp over(_dsl, _step, _earlier), do: []

  defp body(dsl, step, known) do
    model(dsl, step) ++ pure(dsl, step) ++ executor(dsl, step, known) ++ contract(dsl, step)
  end

  @contract_checks [:requires, :ensures, :invariant]

  defp contract(dsl, step) do
    module = Verifier.get_persisted(dsl, :module)

    checks =
      for option <- @contract_checks,
          reference = Map.get(step, option),
          reference != nil,
          not remote?(reference, module) do
        error(
          dsl,
          step,
          "#{option} is #{describe(reference)}; name a {module, function} or a remote capture " <>
            "(&Module.function/2), not a local capture or an anonymous function"
        )
      end

    checks ++ outcomes(dsl, step)
  end

  defp remote?({module, function}, _flow) when is_atom(module) and is_atom(function), do: true

  defp remote?(fun, flow) when is_function(fun, 2) do
    info = Function.info(fun)
    info[:type] == :external and info[:module] != flow
  end

  defp remote?(_reference, _flow), do: false

  defp describe(fun) when is_function(fun) do
    info = Function.info(fun)

    if info[:type] == :external,
      do: "a capture of #{inspect(info[:module])}.#{info[:name]}/#{info[:arity]} inside the flow",
      else: "an anonymous function"
  end

  defp describe(other), do: inspect(other)

  defp outcomes(_dsl, %Step{outcomes: nil}), do: []

  defp outcomes(dsl, %Step{outcomes: outcomes} = step) do
    for outcome <- outcomes, not outcome?(outcome) do
      error(
        dsl,
        step,
        "outcome #{inspect(outcome)} is not :ok, {:retry, reason} or {:error, reason}"
      )
    end
  end

  defp outcome?(:ok), do: true
  defp outcome?({kind, _reason}) when kind in [:retry, :error], do: true
  defp outcome?(_outcome), do: false

  defp model(dsl, %Step{executor: executor} = step) when executor in [nil, :model] do
    for option <- Step.model_options(), Map.get(step, option) != nil do
      error(
        dsl,
        step,
        "#{option} is an option of the model executor; declare it in `model`'s `role_options`"
      )
    end
  end

  defp model(dsl, %Step{executor: executor} = step) do
    for option <- Step.model_options(), Map.get(step, option) != nil do
      error(
        dsl,
        step,
        "#{option} is an option of the model executor, and a #{inspect(executor)} step has no model"
      )
    end
  end

  defp pure(dsl, %Step{kind: :step, pure: true, compensate: module} = step)
       when not is_nil(module),
       do: [error(dsl, step, "a pure step reruns freely and has nothing to compensate")]

  defp pure(_dsl, _step), do: []

  defp executor(dsl, %Step{executor: {:action, resource, action}} = step, {_tools, mode}) do
    case Support.available(resource, mode) do
      :yes ->
        if action in actions(resource),
          do: [],
          else: [error(dsl, step, "#{inspect(resource)} defines no action #{inspect(action)}")]

      :unknown ->
        []

      :no ->
        [
          error(
            dsl,
            step,
            "#{inspect(resource)} does not exist, so it has no action #{inspect(action)}"
          )
        ]
    end
  end

  defp executor(dsl, %Step{executor: {:tool, name}} = step, {tools, _mode}) do
    if MapSet.member?(tools, name),
      do: [],
      else: [error(dsl, step, "tool #{inspect(name)} is not declared")]
  end

  defp executor(dsl, %Step{executor: {:run, module}} = step, {_tools, mode}) do
    case Support.available(module, mode) do
      :yes ->
        if function_exported?(module, :run, 2),
          do: [],
          else: [error(dsl, step, "#{inspect(module)} exports no run/2")]

      :unknown ->
        []

      :no ->
        [error(dsl, step, "#{inspect(module)} does not exist")]
    end
  end

  defp executor(_dsl, _step, _known), do: []

  defp actions(resource) do
    if function_exported?(resource, :spark_dsl_config, 0),
      do: resource |> Spark.Dsl.Extension.get_entities([:actions]) |> Enum.map(& &1.name),
      else: []
  end

  defp error(dsl, step, message),
    do: Support.error(dsl, [:flow, step.name], "step #{inspect(step.name)}: #{message}")
end
