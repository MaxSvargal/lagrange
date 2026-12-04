defmodule Lagrange.Engine.Profiles.Defaults do
  @moduledoc """
  The profiles the platform ships, built from the launch path's application
  configuration (`agents/FR-275`). An empty or unreadable registry runs
  every stage on these, so the command line is the shipped one: the golden
  argv test (`GoldenArgvTest`) pins it.

    * **Tiers.** `balanced` is `Lagrange.ModelAccess.Pins`' `model:` for the environment,
      `fast` this module's `fast_model:` (`model-access/FR-031`) and
      `reasoning` the strongest model in the catalog. Every binding is on
      `anthropic`.
    * **Fallback.** `:environment`: `Lagrange.ModelAccess.Pins`' `fallback_model:`, apart from
      every tier (none in dev, so no `--fallback-model`).
    * **Ladders** are `Roles.Model`'s `efforts:` per role, each effort a rung
      (`agents/FR-276`); the planner's `brief` and `settle` passes read its
      `brief:` row, the named-method items its `designer:` row.
    * **Turns:** none for a role, the product's `max_turns/0` for an item
      (`Lagrange.Engine.ProfileSource`), a declared subject's own (`effort/1`).
    * **Tools:** a build stage's list (`agents/FR-324`), the Coder's plan
      call included (`agents/FR-323`), `:default` for any other stage, the
      product's `tools/0` for an item.
    * **Platform tools:** the stage's grant for a build role, the variant
      grant's tools for an item.
    * **Suggestions** (`agents/FR-293`): on for the coder and the verifier,
      off for every other subject.
    * **Images** (`image.generate`): Nano Banana 2.1, at most 2K, 1K and
      1:1 unless asked.

  The code ceilings sit beside them (`ceiling/1`): turns 200 for anything
  that is not an item, the product's `max_turns/0` for an item.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Grants
  alias Lagrange.Engine.Models
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.ProfileSource
  alias Lagrange.Engine.Profiles.Profile
  alias Lagrange.Engine.Profiles.Subjects
  alias Lagrange.Engine.RunWorkspace
  alias Lagrange.Engine.StageTools

  @role_turn_ceiling 200
  @run_budget_usd 40
  @reasoning_model "claude-opus-5-5"

  @escalation %{"max_steps" => 8, "max_files" => 12, "on_schema_change" => true}
  @build_tools ~w(Agent Bash Edit Glob Grep LS MultiEdit Read TodoWrite Write)
  @image %{
    "model" => "gemini-nano-banana-2.1",
    "max_size" => "2K",
    "default_size" => "1K",
    "default_aspect" => "1:1"
  }

  @doc "The shipped profile of `subject`."
  @spec for(Subjects.subject()) :: Profile.t()
  def for(subject) do
    base = %Profile{
      tier: :balanced,
      fallback_tier: :environment,
      escalation: @escalation,
      web_fetch: :never
    }

    case Subjects.kind(subject) do
      :role ->
        {role, _pass} = step = Subjects.step(subject) || {nil, nil}

        %{
          base
          | ladder: ladder(ladder_row(step)),
            max_turns: nil,
            tools: builtin_tools(step),
            platform_tools: build_tools(step),
            suggestions: Pipelines.capability(Pipelines.owner(role), role, :suggests_profile)
        }

      :item ->
        %{
          base
          | ladder: ladder(:designer),
            max_turns: item_turns(),
            tools: ProfileSource.tools(Pipelines.profile_source()),
            platform_tools: Grants.ceilings(:variant) |> Map.keys() |> Enum.sort()
        }

      :reader ->
        %{base | tier: :fast, fallback_tier: nil, ladder: [], tools: [], platform_tools: []}

      :declared ->
        declared(base, subject)

      :prompt ->
        %{base | ladder: [], tools: [], platform_tools: []}

      :image ->
        %{base | fallback_tier: nil, ladder: [], tools: [], platform_tools: [], image: @image}
    end
  end

  @doc """
  What a run may spend when no layer and no plan cap says otherwise, in
  USD (`agents/FR-424`): the highest shipped plan cap.
  """
  @spec run_budget_usd() :: Decimal.t()
  def run_budget_usd, do: Decimal.new(@run_budget_usd)

  @doc "The highest `max_turns` any layer may give `subject`."
  @spec ceiling(Subjects.subject()) :: pos_integer()
  def ceiling(subject) do
    if Subjects.kind(subject) == :item,
      do: item_turns() || @role_turn_ceiling,
      else: @role_turn_ceiling
  end

  @doc """
  The shipped tier bindings: tier => `%{model:, provider:, backend:}`, or `nil` for a
  tier this environment leaves unbound.
  """
  @spec tiers() :: %{atom() => %{model: String.t(), provider: atom(), backend: atom()} | nil}
  def tiers do
    config = Models.pinned()

    %{
      fast:
        bound_to(
          Keyword.get(
            Lagrange.Config.get_env(:lagrange_engine, __MODULE__, []),
            :fast_model,
            "claude-haiku-4-5-20251001"
          )
        ),
      balanced: bound_to(Keyword.get(config, :model)),
      reasoning: bound_to(@reasoning_model)
    }
  end

  @doc "The environment's CLI fallback model, which `fallback_tier: :environment` names."
  @spec fallback_model() :: String.t() | nil
  def fallback_model do
    case Keyword.get(Models.pinned(), :fallback_model) do
      nil -> nil
      model -> to_string(model)
    end
  end

  defp bound_to(nil), do: nil

  defp bound_to(model),
    do: %{
      model: to_string(model),
      provider: :anthropic,
      backend: :delegated_cli,
      version: :default
    }

  defp ladder(role) do
    Lagrange.Engine.Config.efforts()
    |> Keyword.get(role, [])
    |> Enum.map(&%{effort: &1, tier: nil})
  end

  defp ladder_row({nil, _pass}), do: nil

  defp ladder_row({role, _pass} = step) do
    case Lagrange.Engine.Pipeline.stage_for(step) do
      %{role: ^role, ladder: ladder} when not is_nil(ladder) -> ladder
      _undeclared -> role
    end
  end

  defp builtin_tools(step) do
    if RunWorkspace.needed?(step), do: @build_tools, else: :default
  end

  defp build_tools(step), do: step |> StageTools.granted() |> Map.keys() |> Enum.sort()

  defp item_turns, do: ProfileSource.max_turns(Pipelines.profile_source())

  defp declared(base, subject) do
    config = ProfileSource.effort(Pipelines.profile_source(), subject)
    effort = Keyword.get(config, :effort)

    %{
      base
      | ladder: if(effort, do: [%{effort: effort, tier: nil}], else: []),
        max_turns: Keyword.get(config, :max_turns),
        tools: :default,
        platform_tools: []
    }
  end
end
