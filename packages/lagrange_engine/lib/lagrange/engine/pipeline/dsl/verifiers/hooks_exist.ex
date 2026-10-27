defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.HooksExist do
  @moduledoc """
  Every hook a declaration names exists at the arity the engine calls it with,
  and every section module implements its behaviour (`agents/FR-392`).

  A hook module must not read the pipeline at compile time: the check loads it.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Pipeline.Dsl.Gate
  alias Lagrange.Engine.Pipeline.Dsl.CheckEntity
  alias Lagrange.Engine.Pipeline.Dsl.StageEntity
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Spark.Dsl.Verifier

  @stage_hooks [
    guard: {2, "(run, scope)"},
    salvage: {2, "(run, scope)"},
    opener: {2, "(stage, opts)"}
  ]

  @artifact_hooks [
    extract: {2, "(run, stage_or_gate)"},
    cast: {1, "(value)"},
    preview: {1, "(artifact)"},
    diff: {2, "(artifact, artifact)"}
  ]

  @sections [
    {[:lifecycle], :module, Lagrange.Engine.Lifecycle},
    {[:lifecycle], :restore, Lagrange.Engine.Restorable},
    {[:prompt], :module, Lagrange.Engine.PromptSource},
    {[:profile], :module, Lagrange.Engine.ProfileSource},
    {[:observe], :module, Lagrange.Engine.Observer}
  ]

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, mode) do
    entities = Verifier.get_entities(dsl, [:pipeline])
    stages = for %StageEntity{} = stage <- entities, do: stage

    shared =
      for hook <- Verifier.get_option(dsl, [:pipeline], :preflight) || [],
          error = hook_error(hook, 3, "(run, role, scope)", mode),
          do: Support.error(dsl, [:pipeline, :preflight], "pipeline preflight: #{error}")

    shared ++
      Enum.flat_map(stages, &stage_errors(dsl, &1, mode)) ++
      check_errors(dsl, mode) ++
      artifact_errors(dsl, mode) ++
      gate_errors(dsl, mode) ++ section_errors(dsl, mode)
  end

  defp stage_errors(dsl, stage, mode) do
    named =
      for {key, {arity, call}} <- @stage_hooks,
          hook = Map.fetch!(stage, key),
          hook != nil,
          error = hook_error(hook, arity, call, mode),
          do: "#{key} #{error}"

    listed =
      for {key, arity, call} <- [
            {:preflight, 3, "(run, role, scope)"},
            {:effects, 2, "(run, stage)"}
          ],
          hook <- Map.fetch!(stage, key),
          error = hook_error(hook, arity, call, mode),
          do: "#{key} #{error}"

    asks = asks_errors(stage.asks, mode)

    for message <- named ++ listed ++ asks do
      Support.error(
        dsl,
        [:pipeline, :stage, stage.role],
        "stage #{Support.name({stage.role, stage.pass})}: #{message}"
      )
    end
  end

  defp asks_errors(nil, _mode), do: []

  defp asks_errors(module, mode) do
    for {function, arity} <- [kind: 0, ask?: 1, assumed: 1],
        error = hook_error({module, function}, arity, "", mode),
        do: "asks #{error}"
  end

  defp check_errors(dsl, mode) do
    for %CheckEntity{name: name, send_back: send_back} <- Verifier.get_entities(dsl, [:checks]),
        send_back != nil,
        error = hook_error(send_back, 2, "(run, stage)", mode) do
      Support.error(
        dsl,
        [:checks, :check, name],
        "check #{inspect(name)}: send_back #{error}"
      )
    end
  end

  defp artifact_errors(dsl, mode) do
    for artifact <- Lagrange.Engine.Pipeline.Info.artifacts(dsl),
        {key, {arity, call}} <- @artifact_hooks,
        hook = Map.fetch!(artifact, key),
        hook != nil,
        error = hook_error(hook, arity, call, mode) do
      Support.error(
        dsl,
        [:artifacts, :artifact, artifact.name],
        "artifact #{inspect(artifact.name)}: #{key} #{error}"
      )
    end
  end

  defp gate_errors(dsl, mode) do
    for %Gate{name: name, answer: answer} <- Verifier.get_entities(dsl, [:gates]),
        error = answer && hook_error(answer, 3, "(gate, decision, scope)", mode) do
      Support.error(dsl, [:gates, :gate, name], "gate #{inspect(name)}: answer #{error}")
    end
  end

  defp section_errors(dsl, mode) do
    modules =
      for {path, key, behaviour} <- @sections,
          module = Verifier.get_option(dsl, path, key),
          module != nil,
          do: {path ++ [key], module, behaviour}

    invariants =
      for module <- Verifier.get_option(dsl, [:lifecycle], :invariants) || [],
          do: {[:lifecycle, :invariants], module, Lagrange.Engine.Invariant}

    for {path, module, behaviour} <- modules ++ invariants,
        message = behaviour_error(module, behaviour, mode) do
      Support.error(dsl, path, "#{Enum.join(path, " ")}: #{message}")
    end
  end

  defp behaviour_error(module, behaviour, mode) do
    case Support.available(module, mode) do
      :unknown ->
        nil

      :no ->
        "module #{inspect(module)} does not exist"

      :yes ->
        if Spark.implements_behaviour?(module, behaviour),
          do: nil,
          else: "module #{inspect(module)} does not implement #{inspect(behaviour)}"
    end
  end

  defp hook_error({module, function} = hook, arity, call, mode)
       when is_atom(module) and is_atom(function) do
    case Support.available(module, mode) do
      :unknown ->
        nil

      :no ->
        "#{inspect(hook)} names module #{inspect(module)}, which does not exist"

      :yes ->
        if function_exported?(module, function, arity),
          do: nil,
          else:
            "#{inspect(hook)} is not a function: #{inspect(module)}.#{function}/#{arity} is undefined, and the engine calls it as #{function}#{call}"
    end
  end

  defp hook_error(hook, _arity, _call, _mode),
    do: "#{inspect(hook)} is not a {module, function} pair"
end
