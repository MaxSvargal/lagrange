defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.ChecksDeclared do
  @moduledoc """
  Every check a stage names is declared, every declared check is a check, what
  it judges is there when it is judged, and what a failure does names a harm,
  a cause and a gate that exist (`agents/FR-409`).

  A cause is known when the engine, this pipeline or a pipeline registered
  under `config :lagrange_engine, :pipelines` declares it: those are the causes a run
  can end with.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Pipeline.Dsl.Cause
  alias Lagrange.Engine.Pipeline.Dsl.CheckEntity
  alias Lagrange.Engine.Pipeline.Dsl.Artifact
  alias Lagrange.Engine.Pipeline.Dsl.Gate
  alias Lagrange.Engine.Pipeline.Dsl.StageEntity
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Spark.Dsl.Verifier

  @harms [:lost_data, :tenant_isolation, :wrong_charge, :security]

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, mode) do
    checks = Verifier.get_entities(dsl, [:checks])
    stages = for %StageEntity{} = stage <- Verifier.get_entities(dsl, [:pipeline]), do: stage
    declared = for %CheckEntity{name: name} <- checks, do: name

    Enum.flat_map(checks, &check_errors(dsl, &1, mode)) ++
      Enum.flat_map(stages, &stage_errors(dsl, &1, declared)) ++
      judged_errors(dsl, checks, stages, mode) ++
      hold_errors(dsl, checks, mode)
  end

  defp judged_errors(dsl, checks, stages, mode) do
    case Support.engine_artifacts(dsl, mode) do
      :unknown -> []
      engine -> judged_errors(dsl, checks, stages, engine, Support.gate_produces(dsl))
    end
  end

  defp judged_errors(dsl, checks, stages, engine, gates) do
    own = for %Artifact{} = artifact <- Verifier.get_entities(dsl, [:artifacts]), do: artifact
    types = MapSet.new(engine ++ Enum.map(own, & &1.name))
    by_name = Map.new(checks, &{&1.name, &1})

    undeclared =
      for %CheckEntity{judges: judged} = check <- checks,
          judged != :run,
          not MapSet.member?(types, judged) do
        Support.error(
          dsl,
          [:checks, :check, check.name],
          "check #{inspect(check.name)} judges #{inspect(judged)}, which is neither :run nor a declared artifact type"
        )
      end

    supplied = for artifact <- own, artifact.supplied, do: artifact.name

    {placed, _available} =
      Enum.reduce(stages, {[], MapSet.new(engine ++ supplied)}, fn stage, {errors, available} ->
        produced = MapSet.new(stage.produces)

        errors =
          errors ++
            placed_errors(dsl, stage, :preconditions, by_name, available) ++
            placed_errors(dsl, stage, :after, by_name, produced)

        {errors,
         MapSet.union(available, MapSet.new(stage.produces ++ Map.get(gates, stage.gate, [])))}
      end)

    undeclared ++ placed
  end

  defp placed_errors(dsl, stage, placement, by_name, available) do
    for name <- Map.fetch!(stage, placement),
        %CheckEntity{judges: judged} <- [Map.get(by_name, name)],
        judged != :run,
        not MapSet.member?(available, judged) do
      Support.error(
        dsl,
        [:pipeline, :stage, stage.role],
        "stage #{Support.name({stage.role, stage.pass})}: #{placement} check #{inspect(name)} judges #{inspect(judged)}, " <>
          if(placement == :after,
            do: "which the stage does not produce",
            else: "which no earlier stage or gate produces and admission does not supply"
          )
      )
    end
  end

  defp check_errors(dsl, check, mode) do
    messages =
      case behaviour_error(check.implementation, mode) do
        nil -> refusal_errors(check, known_causes(dsl, mode))
        message -> [message]
      end

    for message <- messages do
      Support.error(
        dsl,
        [:checks, :check, check.name],
        "check #{inspect(check.name)}: #{message}"
      )
    end
  end

  defp behaviour_error(module, mode) do
    case Support.available(module, mode) do
      :unknown ->
        nil

      :no ->
        "implementation #{inspect(module)} does not exist"

      :yes ->
        if function_exported?(module, :judge, 2) and
             Spark.implements_behaviour?(module, Lagrange.Engine.Check),
           do: nil,
           else:
             "implementation #{inspect(module)} does not implement #{inspect(Lagrange.Engine.Check)}"
    end
  end

  defp refusal_errors(%CheckEntity{refuses_on: nil}, _known), do: []

  defp refusal_errors(%CheckEntity{refuses_on: {harm, cause}}, known)
       when is_atom(harm) and is_atom(cause) do
    harm_error =
      if harm in @harms,
        do: [],
        else: [
          "refuses_on names harm #{inspect(harm)}, which is none of #{inspect(@harms)}"
        ]

    harm_error ++ cause_error(cause, known)
  end

  defp refusal_errors(%CheckEntity{refuses_on: other}, _known),
    do: ["refuses_on #{inspect(other)} is not a {harm, cause} pair"]

  defp cause_error(_cause, :unknown), do: []

  defp cause_error(cause, known) do
    if cause in known,
      do: [],
      else: ["refuses_on names cause #{inspect(cause)}, which is not a terminal cause"]
  end

  defp known_causes(dsl, mode) do
    own = for %Cause{name: name} <- Verifier.get_entities(dsl, [:causes]), do: name

    cond do
      Verifier.get_persisted(dsl, :module) == Lagrange.Engine.Declaration ->
        own

      Support.available(Lagrange.Engine.Declaration, mode) == :yes ->
        case registered_causes(Verifier.get_persisted(dsl, :module), mode) do
          :unknown -> :unknown
          registered -> own ++ causes_of(Lagrange.Engine.Declaration) ++ registered
        end

      true ->
        :unknown
    end
  end

  defp registered_causes(module, mode) do
    others =
      Enum.reject(Lagrange.Config.get_env(:lagrange_engine, :pipelines, []), &(&1 == module))

    if Enum.all?(others, &(Support.available(&1, mode) == :yes)),
      do: Enum.flat_map(others, &causes_of/1),
      else: :unknown
  end

  defp causes_of(module),
    do: for(%Cause{name: name} <- Spark.Dsl.Extension.get_entities(module, [:causes]), do: name)

  defp stage_errors(dsl, stage, declared) do
    for {key, names} <- [preconditions: stage.preconditions, after: stage.after],
        name <- names,
        name not in declared do
      Support.error(
        dsl,
        [:pipeline, :stage, stage.role],
        "stage #{Support.name({stage.role, stage.pass})}: #{key} names check #{inspect(name)}, which is not declared"
      )
    end
  end

  defp hold_errors(dsl, checks, mode) do
    case known_gates(dsl, mode) do
      :unknown ->
        []

      gates ->
        for %CheckEntity{hold_at: gate} = check <- checks,
            gate != nil,
            gate not in gates do
          Support.error(
            dsl,
            [:checks, :check, check.name],
            "check #{inspect(check.name)}: hold_at names gate #{inspect(gate)}, which is not declared"
          )
        end
    end
  end

  defp known_gates(dsl, mode) do
    own = for %Gate{name: name} <- Verifier.get_entities(dsl, [:gates]), do: name

    case Support.available(Lagrange.Engine.Declaration, mode) do
      :yes ->
        own ++
          for(
            %Gate{name: name} <- Lagrange.Engine.Pipeline.Info.gates(Lagrange.Engine.Declaration),
            do: name
          )

      _ ->
        if Verifier.get_persisted(dsl, :module) == Lagrange.Engine.Declaration,
          do: own,
          else: :unknown
    end
  end
end
