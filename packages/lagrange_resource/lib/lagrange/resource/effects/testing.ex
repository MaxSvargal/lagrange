defmodule Lagrange.Resource.Effects.Testing do
  @moduledoc """
  Test helpers over the outbox (`platform/FR-022`): effects are recorded,
  never run, until a test calls `run_effects/0`.
  """
  @moduledoc tier: :public

  alias Lagrange.Resource.Effects

  defmodule Failed do
    @moduledoc "An effect assertion that did not hold."
    @moduledoc tier: :internal
    defexception [:message]
  end

  @doc "Asserts a run of `name` exists for `key:`."
  @spec assert_effect(atom(), keyword()) :: true
  def assert_effect(name, opts) do
    key = opts |> Keyword.fetch!(:key) |> to_string()

    Effects.outbox().recorded?(name, key) ||
      raise Failed, "expected effect #{inspect(name)} recorded for key #{key}"
  end

  @doc "Refutes a run of `name` for `key:`."
  @spec refute_effect(atom(), keyword()) :: false
  def refute_effect(name, opts) do
    key = opts |> Keyword.fetch!(:key) |> to_string()

    Effects.outbox().recorded?(name, key) &&
      raise Failed, "expected no effect #{inspect(name)} recorded for key #{key}"
  end

  @doc "Makes one attempt at each due run, in the calling process."
  @spec run_effects() :: :ok
  def run_effects, do: Effects.outbox().run_due()
end
