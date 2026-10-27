defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.CapabilitiesDeclared do
  @moduledoc """
  A role's `escalates_to` names a declared stage and its prompt `sections`
  are sections the engine renders or modules implementing
  `Lagrange.Engine.Roles.PromptSections` (`engine/FR-428`); a model option is
  declared in `model`'s `role_options`, never on the role (`agents/FR-461`),
  and under its concern (`engine/FR-472`).
  Whether a stage's `ladder` is configured is the engine's to check, against
  its own configuration.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Executors.Model.Info, as: Model
  alias Lagrange.Engine.Executors.Model.RoleOptions, as: Declared
  alias Lagrange.Engine.Pipeline.Dsl.Role
  alias Lagrange.Engine.Pipeline.Dsl.StageEntity
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Lagrange.Engine.RoleOptions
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
    options = for %Declared{} = options <- Verifier.get_entities(dsl, [:model]), do: options
    steps = MapSet.new(stages, &{&1.role, &1.pass})
    staged = MapSet.new(stages, & &1.role)

    moved =
      for role <- roles, option <- RoleOptions.model(), Map.get(role, option.name) != nil do
        Support.error(
          dsl,
          [:roles, :role, role.name],
          "role #{inspect(role.name)}: #{option.name} is an option of the model executor; " <>
            "declare it in `model do role_options #{inspect(role.name)}, " <>
            "#{option.concern}: [#{RoleOptions.key(option)}: ...] end`"
        )
      end

    flat =
      for options <- options,
          option <- RoleOptions.model(),
          Map.get(options, option.name) != nil do
        Support.error(
          dsl,
          [:model, :role_options, options.role],
          "role #{inspect(options.role)}: put `#{RoleOptions.key(option)}` under " <>
            "`#{option.concern}:`, as `role_options #{inspect(options.role)}, " <>
            "#{option.concern}: [#{RoleOptions.key(option)}: ...]`"
        )
      end

    declared =
      for options <- options,
          message <- refusals(Map.new(Model.flatten(options)), staged, steps) do
        Support.error(
          dsl,
          [:model, :role_options, options.role],
          "role #{inspect(options.role)}: #{message}"
        )
      end

    moved ++ flat ++ declared
  end

  defp refusals(options, staged, steps) do
    escalation(options.escalates_to, staged, steps) ++ sections(options.prompt_sections)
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
    for name <- names, name not in @prompt_sections, not section_module?(name) do
      "prompt sections names #{inspect(name)}; the engine renders #{inspect(@prompt_sections)} " <>
        "or a module implementing Lagrange.Engine.Roles.PromptSections"
    end
  end

  defp section_module?(name) do
    Code.ensure_compiled(name) == {:module, name} and function_exported?(name, :section, 2) and
      function_exported?(name, :sections, 0)
  end
end
