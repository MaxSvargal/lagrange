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
  @base_policy "lagrange_tenant_base"
  @base_statement :lagrange_tenant_base_policy

  @doc "The setting the policies read."
  @spec setting() :: String.t()
  def setting, do: @setting

  @doc "The name of the policy on every tenant table."
  @spec policy() :: String.t()
  def policy, do: @policy

  @doc "The name of the `custom_statements` entry that carries the policy."
  @spec statement() :: atom()
  def statement, do: @statement

  @doc "The name of the permissive base policy beside the tenant policy (`platform/FR-248`)."
  @spec base_policy() :: String.t()
  def base_policy, do: @base_policy

  @doc "The name of the `custom_statements` entry that carries the base policy."
  @spec base_statement() :: atom()
  def base_statement, do: @base_statement

  @doc "The platform's own policies on a tenant table: the tenant policy and its base."
  @spec policies() :: [String.t()]
  def policies, do: [@policy, @base_policy]

  @doc """
  The `{up, down}` SQL of the tenant policy: a RESTRICTIVE policy admitting
  `table`'s rows whose `key` is the current tenant (`platform/FR-078`). Being
  restrictive, it only narrows what the table's permissive policies admit
  (`platform/FR-248`); `base_statements/1` is the permissive one beside it.
  """
  @spec statements(String.t(), atom(), :uuid | :text) :: {String.t(), String.t()}
  def statements(table, key, type) do
    current =
      case type do
        :uuid -> "NULLIF(current_setting('#{@setting}', true), '')::uuid"
        :text -> "NULLIF(current_setting('#{@setting}', true), '')"
      end

    predicate = ~s{"#{key}" = #{current}}

    {~s{CREATE POLICY #{@policy} ON "#{table}" AS RESTRICTIVE } <>
       ~s{USING (#{predicate}) WITH CHECK (#{predicate})},
     ~s{DROP POLICY IF EXISTS #{@policy} ON "#{table}"}}
  end

  @doc """
  The `{up, down}` SQL of the base policy: a permissive policy on `table`
  that admits every row exactly when no other permissive policy is on the
  table (`platform/FR-248`). Alone with the tenant policy, the table admits the
  current tenant's rows; beside a product's own permissive policy it admits
  nothing, so the product's policy and the tenant policy both bind.
  """
  @spec base_statements(String.t()) :: {String.t(), String.t()}
  def base_statements(table) do
    alone =
      "NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policy p " <>
        ~s{WHERE p.polrelid = '"#{table}"'::regclass AND p.polpermissive } <>
        "AND p.polname <> '#{@base_policy}')"

    {~s{CREATE POLICY #{@base_policy} ON "#{table}" USING (#{alone}) WITH CHECK (#{alone})},
     ~s{DROP POLICY IF EXISTS #{@base_policy} ON "#{table}"}}
  end

  @doc "Whether the platform's row-level security switch is on."
  @spec enabled?() :: boolean()
  def enabled?,
    do: Lagrange.Config.get_env(:lagrange_kernel, :row_level_security, false) == true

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
