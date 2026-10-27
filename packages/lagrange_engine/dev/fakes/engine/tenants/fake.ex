defmodule Lagrange.Engine.Tenants.Fake do
  @moduledoc """
  `Lagrange.Engine.Tenants` without a platform, for tests and a credential-less
  dev (`engine/FR-442`). `put_tenant/1` and `put_operator/1` add rows to a
  public ETS table; `notify_run_failure/1` keeps the failure for
  `notified/0`.
  """
  @behaviour Lagrange.Engine.Tenants

  @table __MODULE__

  @doc "Adds or replaces a tenant; `state` defaults to `:active`."
  def put_tenant(%{id: id} = tenant) do
    :ets.insert(table(), {{:tenant, id}, Map.put_new(tenant, :state, :active)})
    :ok
  end

  @doc "Adds or replaces an operator, found by id and by email."
  def put_operator(%{id: _id, email: _email} = operator) do
    :ets.insert(table(), {{:operator, operator.id}, operator})
    :ets.insert(table(), {{:operator_email, to_string(operator.email)}, operator})
    :ok
  end

  @doc "The failures reported, oldest first."
  def notified, do: for({{:notified, _at}, failure} <- :ets.tab2list(table()), do: failure)

  @impl true
  def fetch(id) do
    case :ets.lookup(table(), {:tenant, id}) do
      [{_key, tenant}] -> {:ok, tenant}
      [] -> {:error, :not_found}
    end
  end

  @impl true
  def fetch!(id, fields) do
    {:ok, tenant} = fetch(id)
    Map.take(tenant, fields)
  end

  @impl true
  def active,
    do: for({{:tenant, id}, %{state: :active}} <- :ets.tab2list(table()), do: id)

  @impl true
  def active?(id), do: match?([{_key, %{state: :active}}], :ets.lookup(table(), {:tenant, id}))

  @impl true
  def house_tenant_id do
    Enum.find_value(:ets.tab2list(table()), fn
      {{:tenant, id}, %{house?: true}} -> id
      _other -> nil
    end)
  end

  @impl true
  def ensure(id, name) do
    with {:error, :not_found} <- fetch(id), do: put_tenant(%{id: id, name: name})
    id
  end

  @impl true
  def operator(id) do
    case :ets.lookup(table(), {:operator, id}) do
      [{_key, operator}] -> {:ok, operator}
      [] -> {:error, :not_found}
    end
  end

  @impl true
  def operator_by_email(email) do
    case :ets.lookup(table(), {:operator_email, to_string(email)}) do
      [{_key, operator}] -> {:ok, operator}
      [] -> {:error, :not_found}
    end
  end

  @impl true
  def notify_run_failure(failure) do
    :ets.insert(table(), {{:notified, System.unique_integer([:monotonic])}, failure})
    {:ok, failure}
  end

  defp table do
    case :ets.whereis(@table) do
      :undefined ->
        try do
          :ets.new(@table, [
            :named_table,
            :public,
            :ordered_set,
            {:heir, Process.whereis(:init), nil}
          ])
        rescue
          ArgumentError -> @table
        end

      _tid ->
        @table
    end
  end
end
