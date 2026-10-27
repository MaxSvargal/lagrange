defmodule Axonn.Accounts.PasskeyChallenge do
  @moduledoc """
  A single-use WebAuthn challenge issued to a browser on the studio origin.
  Spent by `Axonn.Passkeys.Challenges.spend/4`; nothing with an actor reaches it.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :axonn_platform,
    domain: Axonn.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Axonn.Resource]

  postgres do
    table("account_passkey_challenges")
  end

  policies do
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "issued to a browser before anyone signs in; no tenant owns it, and every actor is forbidden"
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
      constraints(one_of: [:sign_in, :register])
    end

    attribute :user_id, :uuid do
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
      accept([:ceremony, :user_id])
      change(Axonn.Passkeys.Changes.IssueChallenge)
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
