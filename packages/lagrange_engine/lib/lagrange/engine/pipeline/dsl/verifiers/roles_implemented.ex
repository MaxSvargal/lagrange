defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.RolesImplemented do
  @moduledoc """
  Every declared role has a module implementing `Lagrange.Engine.Roles.Role`, its
  own or its stage's `implementation:`, a flow step that runs it, or a reason
  it has none, every stage runs a declared role and pass, and every
  declared role has a stage (`agents/FR-392`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Pipeline.Dsl.Pass
  alias Lagrange.Engine.Pipeline.Dsl.Role
  alias Lagrange.Engine.Pipeline.Dsl.StageEntity
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Spark.Dsl.Verifier

  @behaviour_module Lagrange.Engine.Roles.Role

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, mode) do
    declared = Verifier.get_entities(dsl, [:roles])
    roles = for %Role{} = role <- declared, do: role
    passes = for %Pass{name: name} <- declared, do: name
    stages = for %StageEntity{} = stage <- Verifier.get_entities(dsl, [:pipeline]), do: stage

    if roles == [] do
      []
    else
      implemented(dsl, implemented_by_stage(roles, stages), mode) ++
        retired(dsl, roles) ++ staged(dsl, roles, stages) ++ passes(dsl, passes, stages)
    end
  end

  defp implemented_by_stage(roles, stages) do
    by_stage =
      for %StageEntity{implementation: module} = s <- stages,
          module,
          into: %{},
          do: {s.role, module}

    for role <- roles do
      case role do
        %Role{module: nil, retired?: false} -> %{role | module: Map.get(by_stage, role.name)}
        role -> role
      end
    end
  end

  defp implemented(dsl, roles, mode) do
    for %Role{retired?: false} = role <- roles, message = unimplemented(role, mode), message do
      Support.error(dsl, [:roles, :role, role.name], "role #{inspect(role.name)}: #{message}")
    end
  end

  defp unimplemented(%Role{implemented_by: :step}, _mode), do: nil

  defp unimplemented(%Role{module: nil, not_implemented: reason}, _mode) do
    if is_binary(reason) and String.trim(reason) != "",
      do: nil,
      else: "names no module and gives no `not_implemented` reason"
  end

  defp unimplemented(%Role{module: module}, mode) do
    case Support.available(module, mode) do
      :unknown ->
        nil

      :no ->
        "module #{inspect(module)} does not exist"

      :yes ->
        if Spark.implements_behaviour?(module, @behaviour_module),
          do: nil,
          else: "module #{inspect(module)} does not implement #{inspect(@behaviour_module)}"
    end
  end

  defp retired(dsl, roles) do
    live = for %Role{retired?: false, name: name} <- roles, do: name

    for %Role{retired?: true} = role <- roles, role.reads_as not in live do
      Support.error(
        dsl,
        [:roles, :retired_role, role.name],
        "retired role #{inspect(role.name)} reads as #{inspect(role.reads_as)}, which is not a declared role"
      )
    end
  end

  defp staged(dsl, roles, stages) do
    written = for %Role{retired?: false, name: name} <- roles, do: name
    run = dsl |> run_roles(stages) |> Enum.uniq()

    undeclared =
      for role <- run -- written do
        Support.error(
          dsl,
          [:pipeline, :stage, role],
          "stage #{inspect(role)} runs role #{inspect(role)}, which is not declared; add `role #{inspect(role)}, label: \"…\", module: …` under `roles`"
        )
      end

    idle =
      for role <- written -- run do
        Support.error(
          dsl,
          [:roles, :role, role],
          "role #{inspect(role)} has no stage; add `stage #{inspect(role)}` under `pipeline`, or make it a `retired_role`"
        )
      end

    undeclared ++ idle
  end

  defp run_roles(dsl, stages) do
    if Verifier.get_persisted(dsl, :flow_native?, false),
      do: Enum.map(Verifier.get_persisted(dsl, :stages, []), & &1.role),
      else: Enum.map(stages, & &1.role)
  end

  defp passes(dsl, passes, stages) do
    for %StageEntity{pass: pass} = stage <- stages, pass != nil, pass not in passes do
      Support.error(
        dsl,
        [:pipeline, :stage, stage.role],
        "stage #{Support.name({stage.role, pass})}: pass #{inspect(pass)} is not declared"
      )
    end
  end
end
