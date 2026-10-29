defmodule Lagrange.Tenancy.Stranded do
  @moduledoc """
  Whether a tenant row is wreckage, decided from recorded state.

  The single predicate for name reclaim (`Lagrange.Accounts.OrganizationCreation`),
  destroy (`Lagrange.Tenancy.Validations.IsStranded`), slot counting
  (`Lagrange.Tenancy.FoundingBound`) and the reconciler. All evaluate
  `@conditions` through one function:

    * `stranded?/1`: every condition holds.
    * `obstruction/1`: the first unmet condition, as a refusal's field and
      message. `stranded?/1` is `obstruction/1 == nil`.
    * `abandoned_provision?/1`: same, without the membership check. A superset
      of `stranded?/1`, for reporting only; never filter a destructive path on it.

  Age alone cannot tell a dead provision from a slow one, so
  `provision_claim_expires_at` (written by
  `Lagrange.Tenancy.Changes.HoldProvisionClaim`) breaks the tie:

      NULL                 the provisioning call returned. Nothing is running.
      in the future        something claimed this row and has not finished.
      in the past          whatever claimed it neither finished nor released it.

  The expired case is reported separately so an outgrown
  `Lagrange.Tenancy.provision_claim_seconds/0` is visible. The grace period is an
  independent condition, so an unclaimed row still has to age past it.
  """

  require Ash.Query

  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.Tenant

  @typedoc "One of the conditions a row must satisfy to be wreckage."
  @type condition :: :provisioning | :past_grace | :no_live_claim | :memberless

  # `:memberless` is last because it is the only one that costs a query.
  @conditions [:provisioning, :past_grace, :no_live_claim, :memberless]

  @recorded_state_conditions @conditions -- [:memberless]

  @doc """
  The conditions `stranded?/1` is made of, in evaluation order.
  """
  @spec conditions() :: [condition()]
  def conditions, do: @conditions

  @doc """
  Nothing is provisioning this row and it never finished.

  Recorded state only (state, age, live claim); it skips the member check, so
  it cannot fail. A superset of `stranded?/1`, for reporting only (it backs
  `:provisioning_did_not_finish`): filtering a destroy on it would select rows
  with members.
  """
  @spec abandoned_provision?(Tenant.t() | map()) :: boolean()
  def abandoned_provision?(tenant), do: unmet(tenant, @recorded_state_conditions) == nil

  @doc """
  Abandoned wreckage nobody can reach: every condition in `conditions/0`.

  Fails toward not stranded: an unreadable membership list is not evidence of
  none, and callers act destructively.
  """
  @spec stranded?(Tenant.t() | map()) :: boolean()
  def stranded?(tenant), do: obstruction(tenant) == nil

  @doc """
  Why this row is not wreckage, as the field and message a refusal carries.

  `nil` when it is. `stranded?/1` is defined from this, so the reason and the
  decision cannot disagree.
  """
  @spec obstruction(Tenant.t() | map()) :: nil | {atom(), String.t()}
  def obstruction(tenant) do
    case unmet(tenant, @conditions) do
      nil -> nil
      condition -> {field(condition), message(condition, tenant)}
    end
  end

  # The one evaluation; everything above runs it over a subset of the list.
  defp unmet(tenant, conditions), do: Enum.find(conditions, &(not met?(&1, tenant)))

  defp met?(:provisioning, %{state: :provisioning}), do: true
  defp met?(:provisioning, _tenant), do: false
  defp met?(:past_grace, tenant), do: past_grace?(tenant)
  defp met?(:no_live_claim, tenant), do: not claim_live?(tenant)
  defp met?(:memberless, tenant), do: not has_members?(tenant)

  defp field(:provisioning), do: :state
  defp field(:past_grace), do: :inserted_at
  defp field(:no_live_claim), do: :provision_claim_expires_at
  defp field(:memberless), do: :id

  defp message(:provisioning, %{state: state}),
    do: "is #{state}, and only a provisioning tenant is stranded"

  defp message(:provisioning, _tenant), do: "is not a tenant row in any state"

  defp message(:past_grace, _tenant),
    do: "is inside the provisioning grace period, so this tenant may still be in flight"

  defp message(:no_live_claim, _tenant),
    do: "is a live provisioning claim, so this tenant is still being provisioned"

  defp message(:memberless, _tenant), do: "has members, so it is not stranded"

  @doc """
  Something is provisioning this row, or might still be.

  The complement of `abandoned_provision?/1` for a `:provisioning` row;
  `false` otherwise.
  """
  @spec provision_in_flight?(Tenant.t() | map()) :: boolean()
  def provision_in_flight?(%{state: :provisioning} = tenant),
    do: not abandoned_provision?(tenant)

  def provision_in_flight?(_tenant), do: false

  @doc """
  A claim was written and has run out without being released.

  Not part of any decision: such a row is treated as abandoned. Surfaced so a
  too-short claim constant is visible.
  """
  @spec claim_expired_unreleased?(Tenant.t() | map()) :: boolean()
  def claim_expired_unreleased?(
        %{state: :provisioning, provision_claim_expires_at: %DateTime{}} = tenant
      ) do
    not claim_live?(tenant)
  end

  def claim_expired_unreleased?(_tenant), do: false

  @doc "Whether a provisioning claim on this row has not yet run out."
  @spec claim_live?(Tenant.t() | map()) :: boolean()
  def claim_live?(%{provision_claim_expires_at: %DateTime{} = expires_at}) do
    DateTime.after?(expires_at, DateTime.utc_now())
  end

  def claim_live?(_tenant), do: false

  @doc "Whether the row has aged past `Lagrange.Tenancy.provisioning_grace_seconds/0`."
  @spec past_grace?(Tenant.t() | map()) :: boolean()
  def past_grace?(%{inserted_at: %DateTime{} = inserted_at}) do
    DateTime.diff(DateTime.utc_now(), inserted_at, :second) >=
      Tenancy.provisioning_grace_seconds()
  end

  def past_grace?(_tenant), do: false

  @doc """
  Whether anybody holds a membership in this tenant.

  A read error answers `true`, since callers use this to decide whether a
  destroy is safe.
  """
  @spec has_members?(Tenant.t() | map()) :: boolean()
  def has_members?(%{id: id}) do
    Tenant
    |> Ash.Query.filter(id == ^id and exists(memberships, true))
    |> Ash.exists(authorize?: false)
    |> case do
      {:ok, members?} -> members?
      {:error, _reason} -> true
    end
  end
end
