defmodule Lagrange.Tenancy.FoundingBound do
  @moduledoc """
  How many organizations one account may found: `max/0`, counted over
  `slot_occupying/1`.

  `Lagrange.Tenancy.Validations.WithinFoundingBound` applies it on `:provision`,
  the only action that inserts a tenant row, so every founding path inherits it.

      :active                             occupies
      :suspended                          occupies
      :provisioning, not stranded         occupies
      :provisioning, stranded             does NOT
      :offboarding                        does NOT

  The provisioning lines use `Lagrange.Tenancy.Stranded`'s predicate, so a reclaim
  of a stranded row counts as a creation.

  The number five is provisional and the product owner's; the bound itself is
  not, since every background sweep is `O(tenant count)`. It bounds founding,
  not membership. Concurrent creations can each pass before any commits; that
  race is accepted. Fails closed: a read error is a refusal, never 0.
  """
  require Ash.Query

  alias Lagrange.Tenancy.Stranded

  @organizations_per_account 5

  @doc "The bound."
  @spec max() :: pos_integer()
  def max, do: @organizations_per_account

  @doc """
  The organizations attributable to `account_id` that occupy one of its slots.

  `{:error, reason}` when the rows cannot be read. Callers must treat that as a
  refusal, never as zero.
  """
  @spec slot_occupying(Ash.UUID.t()) :: {:ok, [Ash.Resource.Record.t()]} | {:error, term()}
  def slot_occupying(account_id) do
    Lagrange.Tenancy.Tenant
    |> Ash.Query.new()
    |> Ash.Query.filter(created_by_id == ^account_id)
    |> Ash.read(authorize?: false)
    |> case do
      {:ok, tenants} -> {:ok, Enum.filter(tenants, &occupies_slot?/1)}
      {:error, error} -> {:error, error}
    end
  end

  @doc "How many of `account_id`'s organizations occupy a slot."
  @spec count(Ash.UUID.t()) :: {:ok, non_neg_integer()} | {:error, term()}
  def count(account_id) do
    with {:ok, tenants} <- slot_occupying(account_id), do: {:ok, length(tenants)}
  end

  @doc """
  Whether one more organization fits under the bound for `account_id`.

  Asks "room for one more", not "under the bound", because a reclaim consumes
  a row that occupies no slot and so adds one.
  """
  @spec room_for_one?(Ash.UUID.t()) ::
          :ok | {:refused, :organization_limit_reached} | {:error, term()}
  def room_for_one?(account_id) do
    case count(account_id) do
      {:ok, held} when held + 1 > @organizations_per_account ->
        {:refused, :organization_limit_reached}

      {:ok, _held} ->
        :ok

      {:error, error} ->
        {:error, error}
    end
  end

  @doc """
  Whether one tenant row occupies a slot.

  On a `:provisioning` row it is the complement of
  `Lagrange.Tenancy.Stranded.stranded?/1`.
  """
  @spec occupies_slot?(Ash.Resource.Record.t() | map()) :: boolean()
  def occupies_slot?(%{state: state}) when state in [:active, :suspended], do: true
  def occupies_slot?(%{state: :provisioning} = tenant), do: not Stranded.stranded?(tenant)
  def occupies_slot?(_tenant), do: false
end
