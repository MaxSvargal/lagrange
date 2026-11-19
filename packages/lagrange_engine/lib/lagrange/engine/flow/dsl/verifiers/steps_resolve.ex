defmodule Lagrange.Engine.Flow.Dsl.Verifiers.StepsResolve do
  @moduledoc """
  A flow's steps resolve (`agents/FR-461`): every `next`, arm, `else` and
  `on_deadline` names a step; a map maps over an earlier step; an action
  step names an action its resource defines; a tool step names a declared
  tool; a pure step declares no `compensate:`; a model option sits only
  on a step the model executor runs; and a step's `requires`, `ensures` and
  `invariant` name a `{module, function}` or a remote capture
  (`verification/FR-002`). An `ask:` names a declared gate, `inputs:` name
  earlier steps, and `variants:` sits on a top-level step whose gate offers
  a choice from `:variants` (`agents/FR-476`, `agents/FR-479`). A start
  form declares each field name once (`agents/FR-482`). A name in a `was:`
  or a `retire` belongs to one declaration and no current step, and a
  `retire` resumes at a step (`agents/FR-543`). A detached child joins at
  a later step, and only a detached step joins or forwards (`engine/FR-607`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Flow.Step
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: Support.verdict(errors(dsl, :compiled) ++ form(dsl))

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, mode) do
    steps = Verifier.get_persisted(dsl, :flow_steps, [])

    if Verifier.get_persisted(dsl, :flow_native?, false) do
      names = MapSet.new(steps, & &1.name)
      tools = MapSet.new(Verifier.get_entities(dsl, [:tools]), & &1.name)
      gates = Map.new(Verifier.get_entities(dsl, [:gates]), &{&1.name, &1})

      steps
      |> Enum.with_index()
      |> Enum.flat_map(fn {step, index} ->
        earlier = steps |> Enum.take(index) |> MapSet.new(& &1.name)
        later = steps |> Enum.drop(index + 1) |> MapSet.new(& &1.name)

        own(dsl, step, names, earlier, {tools, mode}) ++
          detached(dsl, step, later) ++
          asks(dsl, step, gates, earlier) ++
          Enum.flat_map(step.steps, &(body(dsl, &1, {tools, mode}) ++ child_asks(dsl, &1, gates)))
      end)
      |> Enum.concat(former(dsl))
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

  defp detached(dsl, %Step{detached: true, joins_at: join} = step, later) do
    if MapSet.member?(later, join),
      do: [],
      else: [error(dsl, step, "joins_at names #{inspect(join)}, which is no later step")]
  end

  defp detached(dsl, %Step{joins_at: join, forwards: forwards} = step, _later) do
    for {option, value} <- [joins_at: join, forwards: forwards],
        value not in [nil, []],
        do: error(dsl, step, "#{option}: belongs to a detached step")
  end

  defp asks(dsl, step, gates, earlier) do
    ask(dsl, step, gates) ++ inputs(dsl, step, earlier) ++ variants(dsl, step, gates)
  end

  defp child_asks(dsl, %Step{variants: count} = step, gates) when is_integer(count),
    do:
      [error(dsl, step, "variants: runs a top-level step, not a map's body")] ++
        ask(dsl, step, gates)

  defp child_asks(dsl, step, gates), do: ask(dsl, step, gates)

  defp ask(_dsl, %Step{ask: nil}, _gates), do: []

  defp ask(dsl, %Step{ask: kind} = step, gates) do
    if Map.has_key?(gates, kind),
      do: [],
      else: [error(dsl, step, "ask names #{inspect(kind)}, which no gate declares")]
  end

  defp inputs(_dsl, %Step{inputs: nil}, _earlier), do: []

  defp inputs(dsl, %Step{inputs: inputs} = step, earlier) do
    for input <- inputs, not MapSet.member?(earlier, input) do
      error(dsl, step, "inputs names #{inspect(input)}, which is no earlier step")
    end
  end

  defp variants(_dsl, %Step{variants: nil}, _gates), do: []

  defp variants(dsl, %Step{variants: _count, ask: nil} = step, _gates),
    do: [error(dsl, step, "variants: needs an ask: whose gate chooses one of them")]

  defp variants(dsl, %Step{ask: kind} = step, gates) do
    case gates do
      %{^kind => %{choices: choices}} ->
        if Enum.any?(choices, &(&1.from == :variants)),
          do: [],
          else: [error(dsl, step, "gate #{inspect(kind)} offers no choice from: :variants")]

      _undeclared ->
        []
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

  defp form(dsl) do
    for {name, count} <-
          dsl |> Verifier.get_entities([:start_form]) |> Enum.frequencies_by(& &1.name),
        count > 1 do
      Support.error(
        dsl,
        [:start_form, name],
        "start_form: field #{inspect(name)} is declared more than once"
      )
    end
  end

  defp former(dsl) do
    steps = Enum.flat_map(Verifier.get_persisted(dsl, :flow_steps, []), &[&1 | &1.steps])
    retired = Verifier.get_persisted(dsl, :flow_retired, [])
    current = MapSet.new(steps, & &1.name)

    owners =
      for(step <- steps, name <- step.was, do: {name, "step #{inspect(step.name)}"}) ++
        for retire <- retired, do: {retire.name, "retire #{inspect(retire.name)}"}

    taken =
      for {name, [_, _ | _] = holders} <- Enum.group_by(owners, &elem(&1, 0), &elem(&1, 1)) do
        Support.error(
          dsl,
          [:flow, name],
          "#{inspect(name)} is a former name of #{Enum.join(holders, " and ")}"
        )
      end

    current_names =
      for {name, holder} <- owners, MapSet.member?(current, name) do
        Support.error(dsl, [:flow, name], "#{holder} names #{inspect(name)}, a current step")
      end

    targets =
      for retire <- retired, not MapSet.member?(current, retire.resume_at) do
        Support.error(
          dsl,
          [:flow, retire.name],
          "retire #{inspect(retire.name)} resumes at #{inspect(retire.resume_at)}, which is no step of this flow"
        )
      end

    taken ++ current_names ++ targets
  end

  defp error(dsl, step, message),
    do: Support.error(dsl, [:flow, step.name], "step #{inspect(step.name)}: #{message}")
end
