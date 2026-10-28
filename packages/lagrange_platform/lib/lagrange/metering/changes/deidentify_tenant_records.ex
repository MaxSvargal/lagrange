defmodule Lagrange.Metering.Changes.DeidentifyTenantRecords do
  @moduledoc """
  Replaces a tenant's identifiers in retained metering records with a
  non-identifying surrogate, as part of offboarding.

  Financial substance (quantities, amounts, periods) is retained so invoices
  and disputes stay resolvable, yet nothing retained may identify the tenant.
  A keyed HMAC satisfies both: rows survive, and the tenant column holds a
  value that does not name anyone.

  The same id under the same key always yields the same surrogate, so
  separately de-identified records and other systems' telemetry still
  correlate with no store. The key makes it one-way: an unkeyed digest of an
  enumerable UUID inverts by lookup.

  The key is not rotatable in place: rotating it splits every tenant's
  records across two surrogates. De-identification is irreversible by design.

  `Lagrange.Metering.TenantLifecycle` calls `offboard/1` inside
  `finalize_offboarding`'s transaction, after Accounts withdrew the
  memberships. The transaction, not the ordering, keeps a failure retryable.

  The tenant's surrogate is recorded in `OffboardedTenant` in the same
  transaction, so a unit written afterwards is stored under it
  (`Lagrange.Metering.Changes.DeidentifyLateWrite`, `metering/FR-031`). A second
  rewrite runs once the transaction has committed, for a unit that landed
  between the first rewrite and the commit.
  """
  require Ash.Query

  alias Lagrange.Metering.AccountingGap
  alias Lagrange.Metering.ConsumptionRecord
  alias Lagrange.Metering.OffboardedTenant
  alias Lagrange.Metering.SpendAuthorization

  @surrogate_prefix "deid_"

  @doc "Records the tenant's surrogate and rewrites its retained records."
  @spec offboard(String.t()) :: :ok | {:error, term()}
  def offboard(tenant_id) do
    with :ok <- mark_offboarded(tenant_id), do: deidentify(tenant_id)
  end

  defp mark_offboarded(tenant_id) do
    case Ash.create(OffboardedTenant, %{surrogate: surrogate_for(tenant_id)},
           action: :mark,
           authorize?: false
         ) do
      {:ok, _marked} -> :ok
      {:error, reason} -> {:error, {OffboardedTenant, reason}}
    end
  end

  @doc """
  Rewrites every retained metering record for `tenant_id` to its surrogate.

  Public so reconciliation can finish a half-de-identified tenant.
  """
  @spec deidentify(String.t()) :: :ok | {:error, term()}
  def deidentify(tenant_id) when is_binary(tenant_id) do
    surrogate = surrogate_for(tenant_id)

    # Bulk UPDATEs: a year of rows does not belong in memory, and the rewrite
    # has no per-row decision. Every metering resource with a `tenant_ref`
    # must be listed here, or it keeps tenant identifiers forever.
    Enum.reduce_while(
      [
        {ConsumptionRecord, [:tenant_ref, :tenant_deidentified]},
        {AccountingGap, [:tenant_ref]},
        {SpendAuthorization, [:tenant_ref, :actor_ref]}
      ],
      :ok,
      fn {resource, fields}, :ok ->
        case rewrite(resource, fields, tenant_id, surrogate) do
          :ok -> {:cont, :ok}
          {:error, reason} -> {:halt, {:error, {resource, reason}}}
        end
      end
    )
  end

  @doc """
  The non-identifying reference a tenant id maps to.

  Stable under one key, so separately de-identified records correlate.
  """
  @spec surrogate_for(String.t()) :: String.t()
  def surrogate_for(tenant_id) when is_binary(tenant_id) do
    digest = :crypto.mac(:hmac, :sha256, key(), tenant_id)

    # The prefix makes a surrogate recognisable at a glance; the
    # `tenant_deidentified` flag is the queryable fact. 160 bits is ample.
    @surrogate_prefix <> Base.url_encode64(binary_part(digest, 0, 20), padding: false)
  end

  defp rewrite(resource, fields, tenant_id, surrogate) do
    changes =
      fields
      |> Enum.map(fn
        :tenant_ref -> {:tenant_ref, surrogate}
        :tenant_deidentified -> {:tenant_deidentified, true}
        :actor_ref -> {:actor_ref, nil}
      end)
      |> Map.new()

    resource
    |> Ash.Query.filter(tenant_ref == ^tenant_id)
    |> Ash.bulk_update(:deidentify, changes,
      authorize?: false,
      return_errors?: true,
      strategy: [:stream, :atomic]
    )
    |> case do
      %Ash.BulkResult{status: status} when status in [:success, :notfound] -> :ok
      %Ash.BulkResult{errors: errors} -> {:error, errors}
    end
  end

  @doc "The configured de-identification key; raises when it is unset or under 32 bytes."
  @spec key() :: binary()
  def key do
    case Lagrange.Config.get_env(:lagrange_platform, __MODULE__, [])[:key] do
      key when is_binary(key) and byte_size(key) >= 32 ->
        key

      nil ->
        raise """
        metering de-identification key is not configured.

        Set it in runtime.exs:

            config :lagrange_platform, #{inspect(__MODULE__)},
              key: System.fetch_env!("METERING_DEIDENTIFICATION_KEY")

        Generate one with: Base.encode64(:crypto.strong_rand_bytes(32))

        ⚠️ Rotating this key decorrelates already-de-identified records without
        raising anything. See this module's moduledoc.
        """

      _short ->
        raise "metering de-identification key `config :lagrange_platform, #{inspect(__MODULE__)}, key:` " <>
                "must be at least 32 bytes"
    end
  end
end
