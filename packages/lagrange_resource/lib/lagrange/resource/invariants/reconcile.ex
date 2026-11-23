defmodule Lagrange.Resource.Invariants.Reconcile do
  @moduledoc """
  Hands the sink every broken row of a resource's invariants, whatever wrote
  it (`platform/FR-219`).
  """
  @moduledoc tier: :public

  alias Lagrange.Resource.Invariants.{Info, Invariant, Issue, Rows, Sink}

  require Logger

  @doc """
  Reads every row of each invariant of `resource` that is not `:off` for
  `tenant`, and what its `scan` names, and hands each broken row to the sink.
  With a `nil` tenant it reads the invariants whose rows belong to no tenant,
  and only those. An invariant that cannot be read is logged and the next is
  read.
  """
  @spec run(module(), term()) :: :ok
  def run(resource, tenant) do
    for invariant <- Info.invariants(resource),
        Rows.tenanted?(invariant.on) == not is_nil(tenant),
        do: reconcile(invariant, tenant)

    :ok
  end

  defp reconcile(invariant, tenant) do
    with true <- Invariant.enforcement(invariant, tenant) != :off,
         {:ok, broken} <- Rows.broken(invariant, tenant, :all) do
      Enum.each(broken, &Sink.hand(Issue.new(invariant, &1, tenant)))
    else
      false -> :ok
      {:error, error} -> unread(invariant, error)
    end
  rescue
    error -> unread(invariant, error)
  end

  defp unread(invariant, error) do
    Logger.error(
      "invariant #{Invariant.subject(invariant)} not reconciled: " <> Exception.message(error)
    )
  end
end
