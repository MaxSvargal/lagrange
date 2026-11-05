defmodule Lagrange.ModelAccess do
  @moduledoc """
  How the platform reaches a model provider, and on whose credential.

  The backend (`Lagrange.ModelAccess.Cli`) is a behaviour over an external
  process; this domain holds the one part needing durable, policy-guarded
  storage: the credential. The organization settings surface registers,
  lists, rotates and revokes tenant keys through this domain.

  `Lagrange.ModelAccess.Credential` has no multitenancy strategy, so its policies
  carry the isolation. Offboarding must not delete a credential row: that
  removes the evidence while the key keeps working at the provider.
  `tenant_ref` is an opaque string, not a foreign key, so the row outlives
  the tenant.
  """
  @moduledoc tier: :public

  use Lagrange.Domain,
    boundary: [check: [in: false, out: false]]

  defmodule CredentialProblem do
    @moduledoc """
    A tenant credential that exists but cannot be used, reported as a
    credential problem naming the provider rather than as a run failure.

    No secret and no credential id: this reaches operator-facing messages, so
    only provider, status and a sentence travel.
    """

    @type t :: %__MODULE__{
            provider: String.t(),
            status: :revoked | :expired,
            detail: String.t()
          }

    @enforce_keys [:provider, :status, :detail]
    defstruct [:provider, :status, :detail]
  end

  @doc """
  Whether `tenant_ref` has a credential problem at `provider`.

    * `:ok` — an active credential is present.
    * `:no_credential` — nothing is registered for this pair.
    * `{:credential_problem, %CredentialProblem{}}` — a credential is
      registered and cannot be used.

  Reads regardless of status (unlike `funding_for`), so revoked, expired and
  never-registered get different answers and remedies.

  Runs unauthorized: it is a control-plane check for the tenant the call is
  already made for, before any actor context exists.
  """
  @spec credential_problem(String.t(), String.t()) ::
          :ok | :no_credential | {:credential_problem, CredentialProblem.t()}
  def credential_problem(tenant_ref, provider)
      when is_binary(tenant_ref) and is_binary(provider) do
    case funding_credentials(tenant_ref, provider, authorize?: false, query: [limit: 1]) do
      {:ok, [_active]} -> :ok
      _ -> latest_retired_problem(tenant_ref, provider)
    end
  end

  # Only `provider` and `status` are read; the record (and its secret) is
  # never returned or inspected. Retired rows stay beside the credential that
  # replaced them, so the latest one is the one that names the cause.
  defp latest_retired_problem(tenant_ref, provider) do
    case any_status_credentials(tenant_ref, provider,
           authorize?: false,
           query: [sort: [inserted_at: :desc, id: :desc], limit: 1]
         ) do
      {:ok, [%{status: status, provider: found_provider}]}
      when status in [:revoked, :expired] ->
        {:credential_problem,
         %CredentialProblem{
           provider: found_provider,
           status: status,
           detail: problem_detail(found_provider, status)
         }}

      _ ->
        :no_credential
    end
  end

  # A revoked row here does not stop a launch: the harness authenticates
  # itself, and probing would spend capacity, so an unauthenticated harness
  # surfaces mid-run as a provider refusal.

  # Names the provider and the cause, since the remedies differ.
  defp problem_detail(provider, :revoked) do
    "the credential for `#{provider}` was revoked; the tenant must supply a new one"
  end

  defp problem_detail(provider, :expired) do
    "the credential for `#{provider}` has expired; it may only need renewal"
  end

  resources do
    resource Lagrange.ModelAccess.Credential do
      define(:register_credential, action: :register)
      define(:list_credentials, action: :read)
      define(:get_credential, action: :read, get_by: [:id])
      define(:rotate_credential, action: :rotate)
      define(:revoke_credential, action: :revoke)
      define(:expire_credential, action: :expire)

      define(:funding_credentials, action: :funding_for, args: [:tenant_ref, :provider])

      # Any status, unlike `funding_for`.
      define(:any_status_credentials, action: :any_status_for, args: [:tenant_ref, :provider])
    end

    resource Lagrange.ModelAccess.Tier do
      define(:publish_tier, action: :publish)
      define(:current_tiers, action: :current)
      define(:tier_history, action: :history)
    end

    resource Lagrange.ModelAccess.ImageModel do
      define(:publish_image_model, action: :publish)
      define(:current_image_models, action: :current)
      define(:image_model_history, action: :history)
    end

    resource Lagrange.ModelAccess.PlanCap do
      define(:publish_plan_cap, action: :publish)
      define(:current_plan_caps, action: :current)
      define(:plan_cap_history, action: :history)
    end

    resource Lagrange.ModelAccess.MediaJob do
      define(:submit_media_job, action: :submit)
      define(:media_job_by_ref, action: :by_ref, args: [:provider, :job_ref])
      define(:overdue_media_jobs, action: :overdue)
      define(:complete_media_job, action: :complete)
      define(:fail_media_job, action: :fail, args: [:reason])
    end
  end
end
