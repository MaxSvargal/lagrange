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

  @doc """
  Asserts a run of `name` exists for `key:` in `tenant:`, which a tenant
  effect needs (`platform/FR-140`).
  """
  @spec assert_effect(atom(), keyword()) :: true
  def assert_effect(name, opts) do
    key = opts |> Keyword.fetch!(:key) |> to_string()

    recorded?(name, key, opts) ||
      raise Failed, "expected effect #{inspect(name)} recorded for key #{key}"
  end

  @doc "Refutes a run of `name` for `key:` in `tenant:`."
  @spec refute_effect(atom(), keyword()) :: false
  def refute_effect(name, opts) do
    key = opts |> Keyword.fetch!(:key) |> to_string()

    recorded?(name, key, opts) &&
      raise Failed, "expected no effect #{inspect(name)} recorded for key #{key}"
  end

  defp recorded?(name, key, opts) do
    tenant =
      case opts[:tenant] do
        %{id: id} -> to_string(id)
        nil -> nil
        id -> to_string(id)
      end

    Effects.outbox().recorded?(name, key, tenant)
  end

  @doc "Makes one attempt at each due run, in the calling process."
  @spec run_effects() :: :ok
  def run_effects, do: Effects.outbox().run_due()
end
