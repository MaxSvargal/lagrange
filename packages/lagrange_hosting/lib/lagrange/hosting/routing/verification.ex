defmodule Lagrange.Hosting.Routing.Verification do
  @moduledoc """
  One pending custom domain: whether it has proved control, its promotion and
  its expiry (`routing/custom-domain-authorized-only-when-verified`). The
  product's domain verification calls these on its schedule.

  A resolver error is "no proof yet", never an expiry: the row stays pending
  and is checked again. Every read and write is the platform's, with
  `authorize?: false`, so the guards are the actions' own validations.
  """
  @moduledoc tier: :public

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.Routing.Verify

  @type subject :: {:custom_domain, String.t()}

  @doc "Every event a check, a promotion or an expiry emits."
  @spec events() :: [[atom()]]
  def events do
    for outcome <- [:verified, :refused, :expired] do
      [:lagrange, :routing, :domain_verification, outcome]
    end
  end

  @doc "Whether the row still awaits proof of control."
  @spec pending?(subject()) :: boolean()
  def pending?({:custom_domain, id}), do: pending_registration(id) != nil

  @doc """
  True once the row has proved control, or has left pending (verified,
  detached, released), so nothing is left to wait for.
  """
  @spec proven?(subject()) :: boolean()
  def proven?({:custom_domain, id}) do
    case pending_registration(id) do
      nil -> true
      registration -> registration |> Verify.verify() |> proof(registration)
    end
  end

  @doc """
  Promotes the row if it is still pending. A row that left pending meanwhile
  is settled; a pending row the promotion refuses is an error to retry.
  """
  @spec promote(subject()) :: :ok | {:error, term()}
  def promote({:custom_domain, id}) do
    with %DomainRegistration{} = registration <- pending_registration(id),
         {:error, error} <-
           registration
           |> Ash.Changeset.for_update(:mark_verified, %{})
           |> Ash.update(authorize?: false) do
      refused_promotion(registration.hostname, error, pending_registration(id))
    else
      nil -> :ok
      {:ok, registration} -> emit(:verified, registration, %{})
    end
  end

  @doc """
  Removes the row if it is still pending, freeing the hostname.
  A row promoted meanwhile is left alone.
  """
  @spec expire(subject()) :: :ok
  def expire({:custom_domain, id}) do
    case pending_registration(id) do
      nil -> :ok
      registration -> expire_registration(registration)
    end
  end

  defp proof(result, row) do
    case result do
      :ok -> true
      {:ok, _proof} -> true
      {:error, reason} -> refused(row, reason)
    end
  end

  defp refused(row, reason) do
    emit(:refused, row, %{reason: reason})
    false
  end

  defp refused_promotion(_hostname, _error, nil), do: :ok

  defp refused_promotion(hostname, error, %DomainRegistration{} = registration) do
    Logger.warning(
      "routing: #{hostname} proved control but could not be promoted: #{inspect(error)}"
    )

    emit(:refused, registration, %{reason: {:promotion_failed, error}})
    {:error, error}
  end

  defp expire_registration(registration) do
    case registration
         |> Ash.Changeset.for_destroy(:expire_unverified, %{})
         |> Ash.destroy(authorize?: false) do
      {:error, error} ->
        Logger.warning(
          "routing: #{registration.hostname} is past its verification window but could not " <>
            "be expired: #{inspect(error)}"
        )

      _destroyed ->
        emit(:expired, registration, %{})
    end
  end

  defp pending_registration(id) do
    DomainRegistration
    |> Ash.Query.for_read(:unverified_before, %{cutoff: DateTime.utc_now()})
    |> Ash.Query.filter(id == ^id)
    |> Ash.read_one!(authorize?: false)
  end

  defp emit(outcome, %DomainRegistration{} = registration, metadata) do
    :telemetry.execute(
      [:lagrange, :routing, :domain_verification, outcome],
      %{count: 1},
      Map.merge(metadata, %{
        hostname: registration.hostname,
        tenant_id: registration.tenant_id,
        environment_id: registration.environment_id
      })
    )
  end
end
