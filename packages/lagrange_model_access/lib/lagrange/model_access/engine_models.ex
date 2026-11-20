defmodule Lagrange.ModelAccess.EngineModels do
  @moduledoc """
  `Lagrange.Engine.Models` over the model catalogue, the environment's pins and
  the published tier bindings and plan caps (`engine/FR-441`).
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Engine.Models

  alias Lagrange.ModelAccess.Bounds
  alias Lagrange.ModelAccess.Catalog
  alias Lagrange.ModelAccess.Cli.Args
  alias Lagrange.ModelAccess.ImageModel
  alias Lagrange.ModelAccess.Images.Gemini
  alias Lagrange.ModelAccess.Pins
  alias Lagrange.ModelAccess.PlanCap
  alias Lagrange.ModelAccess.Tier

  @impl true
  def selection(opts), do: Pins.selection(opts)

  @impl true
  def pinned, do: Lagrange.ModelAccess.Config.of(Pins)

  @impl true
  def launch_defaults, do: Lagrange.ModelAccess.Config.of(Args)

  @impl true
  def tiers, do: Catalog.tiers()

  @impl true
  def tier(value), do: Catalog.tier(value)

  @impl true
  def tier_rank(tier), do: Catalog.tier_rank(tier)

  @impl true
  def efforts, do: Catalog.efforts()

  @impl true
  def effort_rank(effort), do: Catalog.effort_rank(effort)

  @impl true
  def accepts_effort?(model, effort), do: Catalog.accepts_effort?(model, effort)

  @impl true
  def check(model, provider), do: Catalog.check(model, provider)

  @impl true
  def provider_id(model, provider), do: Catalog.provider_id(model, provider)

  @impl true
  def builtin_tools, do: Catalog.builtin_tools()

  @impl true
  def residency, do: Lagrange.ModelAccess.Config.residency()

  @impl true
  def candidates(binding), do: Catalog.candidates(binding)

  @impl true
  def max_tokens_per_turn(tier), do: Catalog.max_tokens_per_turn(tier)

  @impl true
  def usd_per_token(tier), do: Catalog.usd_per_token(tier)

  @impl true
  def bounds(nil), do: %{silence_ms: Bounds.no_output_deadline_ms(), ceiling_ms: nil}

  def bounds(role) when is_atom(role),
    do: %{silence_ms: Bounds.no_output_deadline_ms(), ceiling_ms: Bounds.stage_ceiling_ms(role)}

  @impl true
  def current_tiers(opts), do: Lagrange.ModelAccess.current_tiers(opts)

  @impl true
  def current_plan_caps!(opts), do: Lagrange.ModelAccess.current_plan_caps!(opts)

  @impl true
  def current_image_models(opts), do: Lagrange.ModelAccess.current_image_models(opts)

  @impl true
  def rollback(%Tier{} = old, note, opts) do
    old
    |> Map.take([:name, :model, :provider, :backend])
    |> Map.merge(%{note: note, rolled_back_from: old.version})
    |> Lagrange.ModelAccess.publish_tier(opts)
  end

  def rollback(%PlanCap{} = old, note, opts) do
    old
    |> Map.take([:plan, :max_tier, :max_effort, :stage_budget_usd, :run_budget_usd, :fast_output])
    |> Map.merge(%{note: note, rolled_back_from: old.version})
    |> Lagrange.ModelAccess.publish_plan_cap(opts)
  end

  @impl true
  def image_sizes, do: ImageModel.sizes()

  @impl true
  def image_aspects, do: Gemini.aspects()

  @impl true
  def problems(changeset), do: Lagrange.ModelAccess.Changes.Validate.problems(changeset)
end
