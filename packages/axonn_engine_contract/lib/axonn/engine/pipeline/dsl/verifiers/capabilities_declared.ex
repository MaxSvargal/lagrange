defmodule Axonn.Engine.Pipeline.Dsl.Verifiers.CapabilitiesDeclared do
  @moduledoc """
  A role's `escalates_to` names a declared stage and its `prompt_sections`
  are sections the engine renders (`agents/FR-428`). Whether a stage's
  `ladder` is configured is the engine's to check, against its own
  configuration.
  """
  use Spark.Dsl.Verifier

  alias Axonn.Engine.Pipeline.Dsl.Role
  alias Axonn.Engine.Pipeline.Dsl.StageEntity
  alias Axonn.Engine.Pipeline.Dsl.Verifiers.Support
  alias Spark.Dsl.Verifier

  @prompt_sections [:project_items]

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @doc "The sections a role may name in `prompt_sections`."
  @spec prompt_sections() :: [atom()]
  def prompt_sections, do: @prompt_sections

  @doc "The errors in `dsl`; the mode does not matter, nothing here is resolved."
  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, _mode) do
    stages = for %StageEntity{} = stage <- Verifier.get_entities(dsl, [:pipeline]), do: stage
    roles = for %Role{retired?: false} = role <- Verifier.get_entities(dsl, [:roles]), do: role
    steps = MapSet.new(stages, &{&1.role, &1.pass})
    staged = MapSet.new(stages, & &1.role)

    for role <- roles, message <- refusals(role, staged, steps) do
      Support.error(dsl, [:roles, :role, role.name], "role #{inspect(role.name)}: #{message}")
    end
  end

  defp refusals(role, staged, steps) do
    escalation(role.escalates_to, staged, steps) ++ sections(role.prompt_sections)
  end

  defp escalation(nil, _staged, _steps), do: []

  defp escalation({target, pass}, staged, steps) when is_atom(target) and is_atom(pass) do
    cond do
      target not in staged ->
        ["escalates_to names #{inspect(target)}, which no stage declares"]

      pass != nil and {target, pass} not in steps ->
        [
          "escalates_to names pass #{inspect(pass)} of #{inspect(target)}, which no stage declares"
        ]

      true ->
        []
    end
  end

  defp escalation(other, _staged, _steps),
    do: ["escalates_to #{inspect(other)} is not a `{role, pass}` pair"]

  defp sections(names) do
    for name <- names, name not in @prompt_sections do
      "prompt_sections names #{inspect(name)}; the engine renders #{inspect(@prompt_sections)}"
    end
  end
end
