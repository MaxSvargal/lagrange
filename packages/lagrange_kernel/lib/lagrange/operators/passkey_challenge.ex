defmodule Lagrange.Operators.PasskeyChallenge do
  @moduledoc """
  A single-use WebAuthn challenge issued to a browser on the admin origin.
  Spent by `Lagrange.Passkeys.Challenges.spend/4`; nothing with an actor reaches it.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Operators,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("operator_passkey_challenges")
  end

  policies do
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "issued to a browser before an operator signs in; operators belong to no tenant (operators/FR-001)"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :challenge, :binary do
      allow_nil?(false)
      sensitive?(true)
    end

    attribute :ceremony, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:sign_in, :register, :step_up])
    end

    attribute :operator_id, :uuid do
      public?(true)
    end

    attribute :expires_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every challenge row; never member-reachable.")
    end

    create :issue do
      description("Issues a single-use challenge for one ceremony.")
      accept([:ceremony, :operator_id])
      change(Lagrange.Passkeys.Changes.IssueChallenge)
    end

    destroy :spend do
      description("Spends an unexpired challenge, returning it to exactly one caller.")
      change(filter(expr(expires_at > now())))
    end

    destroy :expunge_expired do
      description("Deletes the challenges past their lifetime.")
      change(filter(expr(expires_at <= now())))
    end
  end
end
