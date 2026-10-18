defmodule Axonn.ModelAccess.EngineModels do
  @moduledoc """
  `Axonn.Engine.Models` over the model catalogue, the environment's pins and
  the published tier bindings and plan caps (`agents/FR-441`).
  """
  @behaviour Axonn.Engine.Models

  alias Axonn.ModelAccess.Bounds
  alias Axonn.ModelAccess.Catalog
  alias Axonn.ModelAccess.Cli.Args
  alias Axonn.ModelAccess.ImageModel
  alias Axonn.ModelAccess.Images.Gemini
  alias Axonn.ModelAccess.Pins
  alias Axonn.ModelAccess.PlanCap
  alias Axonn.ModelAccess.Tier

  @impl true
  def selection(opts), do: Pins.selection(opts)

  @impl true
  def pinned, do: Axonn.ModelAccess.Config.of(Pins)

  @impl true
  def launch_defaults, do: Axonn.ModelAccess.Config.of(Args)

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
  def max_tokens_per_turn(tier), do: Catalog.max_tokens_per_turn(tier)

  @impl true
  def usd_per_token(tier), do: Catalog.usd_per_token(tier)

  @impl true
  def bounds(nil), do: %{silence_ms: Bounds.no_output_deadline_ms(), ceiling_ms: nil}

  def bounds(role) when is_atom(role),
    do: %{silence_ms: Bounds.no_output_deadline_ms(), ceiling_ms: Bounds.stage_ceiling_ms(role)}

  @impl true
  def current_tiers(opts), do: Axonn.ModelAccess.current_tiers(opts)

  @impl true
  def current_plan_caps!(opts), do: Axonn.ModelAccess.current_plan_caps!(opts)

  @impl true
  def current_image_models(opts), do: Axonn.ModelAccess.current_image_models(opts)

  @impl true
  def rollback(%Tier{} = old, note, opts) do
    old
    |> Map.take([:name, :model, :provider, :backend])
    |> Map.merge(%{note: note, rolled_back_from: old.version})
    |> Axonn.ModelAccess.publish_tier(opts)
  end

  def rollback(%PlanCap{} = old, note, opts) do
    old
    |> Map.take([:plan, :max_tier, :max_effort, :stage_budget_usd, :run_budget_usd])
    |> Map.merge(%{note: note, rolled_back_from: old.version})
    |> Axonn.ModelAccess.publish_plan_cap(opts)
  end

  @impl true
  def image_sizes, do: ImageModel.sizes()

  @impl true
  def image_aspects, do: Gemini.aspects()

  @impl true
  def problems(changeset), do: Axonn.ModelAccess.Changes.Validate.problems(changeset)
end
