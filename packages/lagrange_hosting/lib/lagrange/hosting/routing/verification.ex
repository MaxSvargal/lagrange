defmodule Lagrange.Hosting.Routing.Verification do
  @moduledoc """
  One pending custom domain or email domain claim: whether it has proved
  control, its promotion and its expiry
  (`routing/custom-domain-authorized-only-when-verified`, `accounts/FR-013`).
  the product's domain verification calls these on its schedule.

  A resolver error is "no proof yet", never an expiry: the row stays pending
  and is checked again. Every read and write is the platform's, with
  `authorize?: false`, so the guards are the actions' own validations.
  """
  @moduledoc tier: :public

  require Ash.Query
  require Logger

  alias Lagrange.Accounts
  alias Lagrange.Accounts.EmailDomainClaim
  alias Lagrange.Accounts.VerifyEmailDomain
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.Routing.Verify

  @type subject :: {:custom_domain | :email_domain, String.t()}

  @doc "Every event a check, a promotion or an expiry emits."
  @spec events() :: [[atom()]]
  def events do
    for kind <- [:domain_verification, :email_domain_verification],
        outcome <- [:verified, :refused, :expired] do
      [:lagrange, prefix(kind), kind, outcome]
    end
  end

  @doc "Whether the row still awaits proof of control."
  @spec pending?(subject()) :: boolean()
  def pending?({:custom_domain, id}), do: pending_registration(id) != nil
  def pending?({:email_domain, id}), do: pending_claim(id) != nil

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

  def proven?({:email_domain, id}) do
    case pending_claim(id) do
      nil -> true
      claim -> claim |> VerifyEmailDomain.verify() |> proof(claim)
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

  def promote({:email_domain, id}) do
    case pending_claim(id) do
      nil -> :ok
      claim -> claim |> promote_claim() |> settled()
    end
  end

  @doc """
  Removes the row if it is still pending, freeing the hostname or the domain.
  A row promoted meanwhile is left alone.
  """
  @spec expire(subject()) :: :ok
  def expire({:custom_domain, id}) do
    case pending_registration(id) do
      nil -> :ok
      registration -> expire_registration(registration)
    end
  end

  def expire({:email_domain, id}) do
    result =
      EmailDomainClaim
      |> Ash.Query.for_read(:unverified_before, %{cutoff: DateTime.utc_now()}, authorize?: false)
      |> Ash.Query.filter(id == ^id)
      |> Ash.bulk_destroy(:release, %{},
        authorize?: false,
        strategy: [:atomic],
        return_records?: true,
        return_errors?: true
      )

    case result do
      %Ash.BulkResult{status: :success, records: records} ->
        Enum.each(records || [], &emit(:expired, &1, %{}))

      %Ash.BulkResult{errors: errors} ->
        Logger.warning(
          "accounts: expired email domain claim #{id} not removed: #{inspect(errors)}"
        )
    end

    :ok
  end

  @doc """
  One claim, now: the settings section's "check now". An already-verified
  claim is returned unchanged.
  """
  @spec attempt(EmailDomainClaim.t()) ::
          {:ok, EmailDomainClaim.t()} | {:error, VerifyEmailDomain.refusal() | term()}
  def attempt(%EmailDomainClaim{verified_at: %DateTime{}} = claim), do: {:ok, claim}

  def attempt(%EmailDomainClaim{} = claim) do
    case VerifyEmailDomain.verify(claim) do
      :ok ->
        promote_claim(claim)

      {:error, reason} ->
        emit(:refused, claim, %{reason: reason})
        {:error, reason}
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

  defp promote_claim(claim) do
    case Accounts.mark_email_domain_verified(claim, authorize?: false) do
      {:ok, verified} ->
        emit(:verified, claim, %{})
        {:ok, verified}

      {:error, error} ->
        Logger.warning(
          "accounts: #{claim.domain} proved control but could not be promoted: " <>
            inspect(error)
        )

        {:error, error}
    end
  end

  defp settled({:ok, _claim}), do: :ok
  defp settled({:error, _error} = error), do: error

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

  defp pending_claim(id) do
    id
    |> pending_claims()
    |> List.first()
  end

  defp pending_claims(id) do
    Accounts.unverified_email_domain_claims!(DateTime.utc_now(),
      query: [filter: [id: id]],
      authorize?: false
    )
  end

  defp prefix(:domain_verification), do: :routing
  defp prefix(:email_domain_verification), do: :accounts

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

  defp emit(outcome, %EmailDomainClaim{} = claim, metadata) do
    :telemetry.execute(
      [:lagrange, :accounts, :email_domain_verification, outcome],
      %{count: 1},
      Map.merge(metadata, %{domain: to_string(claim.domain), tenant_id: claim.tenant_id})
    )
  end
end
