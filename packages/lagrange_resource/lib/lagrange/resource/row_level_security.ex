defmodule Lagrange.Resource.RowLevelSecurity do
  @moduledoc """
  The tenant a transaction's row-level security policies read, and the
  policy derived for a tenant table (`platform/FR-078`).

  The tenant is the transaction-local `lagrange.tenant` setting, set from the
  action's own tenant: `put/2` records it when the action is built and sets it
  at once inside an open transaction; `begin/2`, called by the repo when a
  transaction starts, sets the one recorded for that transaction's resource.
  """
  @moduledoc tier: :extension

  require Logger

  @setting "lagrange.tenant"
  @policy "lagrange_tenant"
  @statement :lagrange_tenant_policy

  @doc "The setting the policies read."
  @spec setting() :: String.t()
  def setting, do: @setting

  @doc "The name of the policy on every tenant table."
  @spec policy() :: String.t()
  def policy, do: @policy

  @doc "The name of the `custom_statements` entry that carries the policy."
  @spec statement() :: atom()
  def statement, do: @statement

  @doc "The `{up, down}` SQL of the policy admitting `table`'s rows whose `key` is the current tenant."
  @spec statements(String.t(), atom(), :uuid | :text) :: {String.t(), String.t()}
  def statements(table, key, type) do
    current =
      case type do
        :uuid -> "NULLIF(current_setting('#{@setting}', true), '')::uuid"
        :text -> "NULLIF(current_setting('#{@setting}', true), '')"
      end

    predicate = ~s{"#{key}" = #{current}}

    {~s{CREATE POLICY #{@policy} ON "#{table}" USING (#{predicate}) WITH CHECK (#{predicate})},
     ~s{DROP POLICY IF EXISTS #{@policy} ON "#{table}"}}
  end

  @doc "Whether the platform's row-level security switch is on."
  @spec enabled?() :: boolean()
  def enabled?,
    do: Lagrange.Config.get_env(:lagrange_platform, :row_level_security, false) == true

  @doc """
  Records `tenant` for `resource`'s next transaction and, inside an open
  transaction, sets it now. A `nil` tenant clears the record.
  """
  @spec put(module(), term()) :: :ok
  def put(resource, tenant) do
    case tenant_id(tenant) do
      nil ->
        Process.delete({__MODULE__, resource})

      id ->
        Process.put({__MODULE__, resource}, id)
        repo = AshPostgres.DataLayer.Info.repo(resource, :mutate)
        if repo.in_transaction?(), do: set(repo, id)
    end

    :ok
  end

  @doc """
  `put/2` for an atomic write. Outside a transaction it gives the write an
  after-action hook, which makes Ash run it in a transaction that `begin/2`
  opens with the tenant set.
  """
  @spec put_atomic(Ash.Changeset.t(), term()) :: {:ok, Ash.Changeset.t()}
  def put_atomic(changeset, tenant) do
    put(changeset.resource, tenant)
    repo = AshPostgres.DataLayer.Info.repo(changeset.resource, :mutate)

    if tenant_id(tenant) && not repo.in_transaction?(),
      do: {:ok, Ash.Changeset.after_action(changeset, fn _changeset, row -> {:ok, row} end)},
      else: {:ok, changeset}
  end

  @doc "Logs that a tenant table was read outside a transaction while the switch is on."
  @spec outside_transaction(module()) :: :ok
  def outside_transaction(resource) do
    if enabled?() do
      Logger.warning(
        "#{inspect(resource)} read outside a transaction: row-level security admits no row; " <>
          "wrap the read in the repo's with_tenant/2"
      )
    end

    :ok
  end

  @doc "Sets the tenant recorded for the transaction's resource. Called at the start of each transaction."
  @spec begin(module(), map()) :: :ok
  def begin(repo, reason) do
    case tenant_id(reason[:tenant]) || recorded(reason) do
      nil -> :ok
      id -> set(repo, id)
    end
  end

  @doc "Sets `tenant` for the open transaction only."
  @spec set(module(), term()) :: :ok
  def set(repo, tenant) do
    repo.query!("SELECT set_config($1, $2, true)", [@setting, tenant_id(tenant)])
    :ok
  end

  defp recorded(%{metadata: %{resource: resource}}), do: Process.delete({__MODULE__, resource})
  defp recorded(_reason), do: nil

  defp tenant_id(nil), do: nil
  defp tenant_id(%{id: id}), do: tenant_id(id)
  defp tenant_id(id) when is_binary(id), do: id
  defp tenant_id(_other), do: nil
end
