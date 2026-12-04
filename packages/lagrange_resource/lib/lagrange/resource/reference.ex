defmodule Lagrange.Resource.Reference do
  @moduledoc """
  Opens a reference inside its tenant and the actor's rights
  (`tenancy/FR-039`): the target is read through its resource's read action
  with `actor:` and `tenant:`, so policies, the tenant filter and
  soft-delete filters apply. Every refusal gives one answer.
  """
  @moduledoc tier: :extension

  require Logger

  @doc """
  The record of `kind` and `id` the `registry:` option's resource holds, read
  with `actor:` and `tenant:`. A target of another tenant, one the actor may
  not read, a deleted one and an unregistered kind each give
  `{:error, :not_found}`; the cause goes to the log with the kind and the
  tenant, never the id.
  """
  @spec resolve(String.t(), term(), keyword()) ::
          {:ok, Ash.Resource.record()} | {:error, :not_found}
  def resolve(kind, id, opts) do
    registry = Keyword.fetch!(opts, :registry)

    with resource when resource != nil <- target(registry, kind),
         {:ok, record} <-
           Ash.get(resource, id,
             actor: opts[:actor],
             tenant: opts[:tenant],
             authorize?: true
           ) do
      {:ok, record}
    else
      refusal -> not_found(kind, opts[:tenant], refusal)
    end
  rescue
    error -> not_found(kind, opts[:tenant], {:error, error})
  end

  defp target(registry, kind) do
    if kind in registry.kinds(), do: registry.resource(kind)
  end

  defp not_found(kind, tenant, refusal) do
    Logger.info(
      "reference of kind #{inspect(kind)} in tenant #{inspect(tenant)} not resolved: #{cause(refusal)}"
    )

    {:error, :not_found}
  end

  defp cause(nil), do: "the kind is not registered"
  defp cause({:error, %{__struct__: struct}}), do: inspect(struct)
  defp cause(_other), do: "the read refused"
end
