defmodule Lagrange.Hosting.WriteHold do
  @moduledoc """
  An environment's writes held on every node through one platform row
  (`hosting/FR-1958`). A row past its `expires_at` counts as released.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  require Ash.Query

  alias Lagrange.Hosting.Actor

  @default_ttl_seconds 600
  @cache_ms 1_000

  postgres do
    table("hosting_write_holds")
  end

  policies do
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "platform-only hosting bookkeeping: no tenant column, every action " <>
        "forbidden to every tenant actor -- reached only by the platform actor " <>
        "and operators through OperatorAccess"
    )
  end

  attributes do
    attribute :environment_ref, :uuid do
      primary_key?(true)
      allow_nil?(false)
      public?(true)
    end

    attribute :held_by, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute(:reason, :string, public?: true)

    attribute :expires_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("The holds, current or expired.")
      pagination(keyset?: true, required?: false)
    end

    create :hold do
      description("Holds an environment's writes until `expires_at`.")
      accept([:environment_ref, :held_by, :reason, :expires_at])
    end

    destroy :release do
      description("Releases an environment's hold.")
      require_atomic?(false)
    end
  end

  @doc """
  Holds `environment_ref`'s writes. `opts`: `held_by:`, `reason:` and
  `ttl_seconds:` (600). A current hold answers `{:error, :held}`.
  """
  @spec hold(String.t(), keyword()) :: {:ok, Ash.Resource.record()} | {:error, :held | term()}
  def hold(environment_ref, opts \\ []) do
    :ok = clear_expired(environment_ref)
    ttl = Keyword.get(opts, :ttl_seconds, @default_ttl_seconds)

    params = %{
      environment_ref: environment_ref,
      held_by: Keyword.get(opts, :held_by, "platform"),
      reason: Keyword.get(opts, :reason),
      expires_at: DateTime.add(DateTime.utc_now(), ttl, :second)
    }

    case Ash.create(__MODULE__, params, action: :hold, actor: Actor.platform()) do
      {:ok, row} ->
        forget(environment_ref)
        {:ok, row}

      {:error, error} ->
        if current(environment_ref) == nil, do: {:error, error}, else: {:error, :held}
    end
  end

  @doc "Releases `environment_ref`'s hold, if any."
  @spec release(String.t()) :: :ok
  def release(environment_ref) do
    query(environment_ref) |> destroy_all()
    forget(environment_ref)
  end

  @doc "Whether `environment_ref` is held, read at most once a second per node."
  @spec held?(String.t()) :: boolean()
  def held?(environment_ref) do
    now = System.monotonic_time(:millisecond)

    case lookup(environment_ref) do
      {held, at} when now - at < @cache_ms ->
        held

      _stale ->
        held = current(environment_ref) != nil
        remember(environment_ref, held, now)
        held
    end
  end

  defp current(environment_ref) do
    now = DateTime.utc_now()

    query(environment_ref)
    |> Ash.Query.filter(expires_at > ^now)
    |> Ash.read_one!(actor: Actor.platform())
  end

  defp clear_expired(environment_ref) do
    now = DateTime.utc_now()
    query(environment_ref) |> Ash.Query.filter(expires_at <= ^now) |> destroy_all()
    :ok
  end

  defp query(environment_ref),
    do: Ash.Query.filter(__MODULE__, environment_ref == ^environment_ref)

  defp destroy_all(query) do
    %Ash.BulkResult{status: :success} =
      Ash.bulk_destroy(query, :release, %{},
        actor: Actor.platform(),
        strategy: [:stream],
        return_errors?: true
      )

    :ok
  end

  @table Lagrange.Hosting.WriteHold.Cache

  defp lookup(environment_ref) do
    if :ets.whereis(@table) != :undefined do
      case :ets.lookup(@table, environment_ref) do
        [{_ref, held, at}] -> {held, at}
        [] -> nil
      end
    end
  end

  defp remember(environment_ref, held, at) do
    if :ets.whereis(@table) != :undefined, do: :ets.insert(@table, {environment_ref, held, at})
  end

  defp forget(environment_ref) do
    if :ets.whereis(@table) != :undefined, do: :ets.delete(@table, environment_ref)
    :ok
  end
end
