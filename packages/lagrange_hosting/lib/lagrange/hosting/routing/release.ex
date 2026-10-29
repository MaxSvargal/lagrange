defmodule Lagrange.Hosting.Routing.Release do
  @moduledoc """
  Releases every registration for an environment.

  Derived and custom alike: releasing only derived addresses on destroy
  would leave a tenant's custom domain pointing at an environment that
  does not exist -- and, once the hostname is reattached elsewhere, at
  whatever takes its place.

  The row is deleted, and the history lives elsewhere. A released
  hostname must be immediately re-attachable, and the unique index on
  `hostname` cannot distinguish a live registration from a tombstoned
  one, so a retained row would block the re-attach and "release" would
  mean "unusable until someone prunes it". Soft-deleting with a nullable
  hostname was the alternative, but it would add a branch to the one
  query that runs mid-handshake just to preserve history
  `AuthorizationRecord` already holds: every decision for the hostname
  is recorded there with its tenant and environment, and outlives the
  registration by design.
  """
  require Logger

  alias Lagrange.Hosting.Routing.DomainRegistration

  @doc """
  Releases all registrations for `environment_id` in one statement.

  Returns `{:ok, count}` when every registration is removed, and
  `{:error, {:domains_not_released, hostnames, errors}}` when the statement
  failed. It is one `DELETE`, so a failure releases none, and `hostnames` is
  every hostname still registered to the environment, read after the failure.
  A second call releases what is left. Called from environment destroy, which
  reports the error as the `:domains` step of a partial destroy.
  """
  @spec release_environment_domains(String.t(), keyword()) ::
          {:ok, non_neg_integer()}
          | {:error, {:domains_not_released, [String.t()], [term()]}}
  def release_environment_domains(environment_id, _opts \\ []) do
    # `DomainRegistration.destroy` has no changes or hooks, so this is
    # one atomic `DELETE ... WHERE environment_id = $1`.
    #
    # `return_records?: true` because an atomic bulk destroy returns no
    # count; `RETURNING` gives the rows actually deleted, with no extra
    # round-trip.
    result =
      environment_id
      |> for_environment()
      |> Ash.bulk_destroy(:destroy, %{},
        authorize?: false,
        strategy: [:atomic, :atomic_batches, :stream],
        return_records?: true,
        return_errors?: true
      )

    case result do
      %Ash.BulkResult{status: :success, records: records} ->
        {:ok, length(records || [])}

      %Ash.BulkResult{errors: errors} ->
        not_released = held_hostnames(environment_id)
        Logger.error("routing: could not release #{inspect(not_released)}: #{inspect(errors)}")
        {:error, {:domains_not_released, not_released, errors || []}}
    end
  end

  defp for_environment(environment_id) do
    Ash.Query.for_read(DomainRegistration, :for_environment, %{environment_id: environment_id})
  end

  defp held_hostnames(environment_id) do
    environment_id
    |> for_environment()
    |> Ash.Query.select([:hostname])
    |> Ash.read!(authorize?: false)
    |> Enum.map(& &1.hostname)
  end
end
