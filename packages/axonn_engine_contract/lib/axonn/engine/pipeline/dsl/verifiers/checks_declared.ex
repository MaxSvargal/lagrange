defmodule Axonn.Engine.Pipeline.Dsl.Verifiers.ChecksDeclared do
  @moduledoc """
  Every check a stage names is declared, every declared check is a check, and
  what a failure does names a harm, a cause and a gate that exist
  (`agents/FR-409`).
  """
  use Spark.Dsl.Verifier

  alias Axonn.Engine.Pipeline.Dsl.Cause
  alias Axonn.Engine.Pipeline.Dsl.CheckEntity
  alias Axonn.Engine.Pipeline.Dsl.Gate
  alias Axonn.Engine.Pipeline.Dsl.StageEntity
  alias Axonn.Engine.Pipeline.Dsl.Verifiers.Support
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
      hold_errors(dsl, checks, mode)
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
             Spark.implements_behaviour?(module, Axonn.Engine.Check),
           do: nil,
           else:
             "implementation #{inspect(module)} does not implement #{inspect(Axonn.Engine.Check)}"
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
      Verifier.get_persisted(dsl, :module) == Axonn.Engine.Declaration ->
        own

      Support.available(Axonn.Engine.Declaration, mode) == :yes ->
        own ++
          for %Cause{name: name} <-
                Spark.Dsl.Extension.get_entities(Axonn.Engine.Declaration, [:causes]),
              do: name

      true ->
        :unknown
    end
  end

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

    case Support.available(Axonn.Engine.Declaration, mode) do
      :yes ->
        own ++
          for(
            %Gate{name: name} <- Axonn.Engine.Pipeline.Info.gates(Axonn.Engine.Declaration),
            do: name
          )

      _ ->
        if Verifier.get_persisted(dsl, :module) == Axonn.Engine.Declaration,
          do: own,
          else: :unknown
    end
  end
end
