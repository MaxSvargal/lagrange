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
        Invariant.enforcement(invariant, tenant) != :off,
        do: reconcile(invariant, tenant)

    :ok
  end

  defp reconcile(invariant, tenant) do
    case Rows.broken(invariant, tenant, :all) do
      {:ok, broken} ->
        Enum.each(broken, &Sink.hand(Issue.new(invariant, &1, tenant)))

      {:error, error} ->
        Logger.error(
          "invariant #{Invariant.subject(invariant)} not reconciled: " <> Exception.message(error)
        )
    end
  end
end
