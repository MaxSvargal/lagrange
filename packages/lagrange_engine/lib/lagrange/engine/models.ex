defmodule Lagrange.Engine.Models do
  @moduledoc """
  The engine's per-run port to the model catalogue (`engine/FR-441`):
  resolve a model from a tier and the environment's pins, read the
  catalogue entries a profile may name, give a stage's bounds and a plan's
  cap, and publish or roll back a tier binding or a plan cap.

  The implementation is `config :lagrange_engine, Lagrange.Engine, models: module`. A
  stage's bounds cross as `%{silence_ms: _, ceiling_ms: _}`.
  """
  @moduledoc tier: :extension

  @type tier :: atom()
  @type bounds :: %{silence_ms: pos_integer(), ceiling_ms: pos_integer() | nil}

  @callback selection(keyword()) :: map()
  @callback pinned() :: keyword()
  @callback launch_defaults() :: keyword()

  @callback tiers() :: [tier()]
  @callback tier(term()) :: tier() | nil
  @callback tier_rank(tier() | nil) :: non_neg_integer() | nil
  @callback efforts() :: [String.t()]
  @callback effort_rank(term()) :: non_neg_integer() | nil
  @callback accepts_effort?(String.t(), String.t()) :: boolean()
  @callback check(String.t(), atom()) :: :ok | {:error, atom()}
  @callback provider_id(String.t() | nil, atom()) :: String.t() | nil
  @callback builtin_tools() :: [String.t()]
  @callback max_tokens_per_turn(tier()) :: pos_integer()
  @callback usd_per_token(tier()) :: Decimal.t()

  @callback bounds(atom() | nil) :: bounds()

  @callback residency() :: %{atom() => [atom()]} | nil
  @callback candidates(map() | nil) :: [map()]

  @callback current_tiers(keyword()) :: {:ok, [struct()]} | {:error, term()}
  @callback current_plan_caps!(keyword()) :: [struct()]
  @callback current_image_models(keyword()) :: {:ok, [struct()]} | {:error, term()}
  @callback rollback(struct(), String.t(), keyword()) :: {:ok, struct()} | {:error, term()}
  @callback image_sizes() :: [atom()]
  @callback image_aspects() :: [String.t()]
  @callback problems(Ash.Changeset.t()) :: [{atom(), String.t()}]

  defp call(callback, args), do: Lagrange.Engine.Binding.call(:models, callback, args)

  def selection(opts), do: call(:selection, [opts])
  def pinned, do: call(:pinned, [])
  def launch_defaults, do: call(:launch_defaults, [])

  def tiers, do: call(:tiers, [])
  def tier(value), do: call(:tier, [value])
  def tier_rank(tier), do: call(:tier_rank, [tier])
  def efforts, do: call(:efforts, [])
  def effort_rank(effort), do: call(:effort_rank, [effort])
  def accepts_effort?(model, effort), do: call(:accepts_effort?, [model, effort])
  def check(model, provider), do: call(:check, [model, provider])
  def provider_id(model, provider), do: call(:provider_id, [model, provider])
  def builtin_tools, do: call(:builtin_tools, [])

  @doc false
  def residency, do: call(:residency, [])

  @doc false
  def candidates(binding), do: call(:candidates, [binding])
  def max_tokens_per_turn(tier), do: call(:max_tokens_per_turn, [tier])
  def usd_per_token(tier), do: call(:usd_per_token, [tier])

  @doc "A stage's bounds for `role`; `nil` reads the silence alone."
  def bounds(role), do: call(:bounds, [role])

  @doc "The no-output deadline every invocation runs under."
  @spec silence_ms() :: pos_integer()
  def silence_ms, do: bounds(nil).silence_ms

  def current_tiers(opts), do: call(:current_tiers, [opts])
  def current_plan_caps!(opts), do: call(:current_plan_caps!, [opts])
  def current_image_models(opts), do: call(:current_image_models, [opts])
  def rollback(old, note, opts), do: call(:rollback, [old, note, opts])
  def image_sizes, do: call(:image_sizes, [])
  def image_aspects, do: call(:image_aspects, [])
  def problems(changeset), do: call(:problems, [changeset])
end
