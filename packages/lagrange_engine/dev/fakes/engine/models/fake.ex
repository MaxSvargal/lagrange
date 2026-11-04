defmodule Lagrange.Engine.Models.Fake do
  @moduledoc """
  An in-memory `Lagrange.Engine.Models` for `:dev` and `:test` (`engine/FR-441`):
  one model per tier, fixed bounds, no published bindings and no database.
  """
  @behaviour Lagrange.Engine.Models

  @tiers [:fast, :balanced, :reasoning]
  @efforts ~w(low medium high xhigh max)
  @models %{"fake-fast" => :fast, "fake-balanced" => :balanced, "fake-reasoning" => :reasoning}
  @silence_ms 60_000
  @ceiling_ms 600_000

  @impl true
  def selection(opts) do
    %{
      model: opts[:model] && to_string(opts[:model]),
      effort: opts[:effort],
      fallback_model: opts[:fallback_model] && to_string(opts[:fallback_model])
    }
  end

  @impl true
  def pinned, do: [model: "fake-balanced", fallback_model: nil]

  @impl true
  def launch_defaults, do: []

  @impl true
  def tiers, do: @tiers

  @impl true
  def tier(tier) when tier in @tiers, do: tier
  def tier(name) when is_binary(name), do: Enum.find(@tiers, &(Atom.to_string(&1) == name))
  def tier(_other), do: nil

  @impl true
  def tier_rank(nil), do: nil
  def tier_rank(tier), do: Enum.find_index(@tiers, &(&1 == tier))

  @impl true
  def efforts, do: @efforts

  @impl true
  def effort_rank(nil), do: nil
  def effort_rank(effort), do: Enum.find_index(@efforts, &(&1 == to_string(effort)))

  @impl true
  def accepts_effort?(_model, effort), do: effort in @efforts

  @impl true
  def check(model, _provider),
    do: if(Map.has_key?(@models, model), do: :ok, else: {:error, :unknown_model})

  @impl true
  def provider_id(model, _provider), do: model

  @impl true
  def builtin_tools, do: ~w(Read Write Edit)

  @impl true
  def residency, do: nil

  @impl true
  def candidates(nil), do: []

  def candidates(binding),
    do: [Map.merge(%{backend: :delegated_cli, jurisdiction: :us, tools?: true}, binding)]

  @impl true
  def max_tokens_per_turn(_tier), do: 1_000

  @impl true
  def usd_per_token(_tier), do: Decimal.new("0.000001")

  @impl true
  def bounds(nil), do: %{silence_ms: @silence_ms, ceiling_ms: nil}
  def bounds(_role), do: %{silence_ms: @silence_ms, ceiling_ms: @ceiling_ms}

  @impl true
  def current_tiers(_opts), do: {:ok, []}

  @impl true
  def current_plan_caps!(_opts), do: []

  @impl true
  def current_image_models(_opts), do: {:ok, []}

  @impl true
  def rollback(_old, _note, _opts), do: {:error, :not_published}

  @impl true
  def image_sizes, do: [:"0.5K", :"1K", :"2K", :"4K"]

  @impl true
  def image_aspects, do: ~w(1:1 2:3 3:2 3:4 4:3 4:5 5:4 9:16 16:9 21:9)

  @impl true
  def problems(_changeset), do: []
end
