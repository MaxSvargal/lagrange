defmodule Lagrange.Hosting.Routing.Ensures do
  @moduledoc """
  What `Lagrange.Hosting.Routing.DomainRegistration`'s writes promise of the row they
  return (`verification/FR-004`, `routing/custom-domain-authorized-only-when-verified`).
  """

  alias Lagrange.Hosting.Routing.DomainRegistration

  @token ~r/\A[A-Za-z0-9_-]{43}\z/

  @doc """
  An attached custom hostname waits for proof with its own challenge token;
  a platform-derived one is active and carries none.
  """
  @spec attached?(DomainRegistration.t(), Ash.Changeset.t()) :: boolean()
  def attached?(%DomainRegistration{kind: :custom} = registration, _changeset),
    do:
      registration.status == :pending and is_binary(registration.verification_token) and
        registration.verification_token =~ @token

  def attached?(%DomainRegistration{kind: :derived} = registration, _changeset),
    do: registration.status == :active and is_nil(registration.verification_token)

  @doc "A promoted registration is active and records when its proof was seen."
  @spec verified?(DomainRegistration.t(), Ash.Changeset.t()) :: boolean()
  def verified?(registration, _changeset),
    do: registration.status == :active and not is_nil(registration.verified_at)

  @doc "A detached registration is releasing and records when it was released."
  @spec released?(DomainRegistration.t(), Ash.Changeset.t()) :: boolean()
  def released?(registration, _changeset),
    do: registration.status == :releasing and not is_nil(registration.released_at)
end
