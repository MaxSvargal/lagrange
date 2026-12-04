defmodule Lagrange.Hosting.Routing.Release do
  @moduledoc """
  Releases every registration for an environment.

  Derived and custom alike. The row is deleted, so a released hostname is immediately
  re-attachable; `AuthorizationRecord` holds the history.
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
