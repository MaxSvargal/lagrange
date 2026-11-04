defmodule Lagrange.Accounts.EmailDomainClaim do
  @moduledoc """
  An organization's claim to an email domain, the proof of it, and the separate
  decision to admit people who hold an address there.

  `verified_at` is a proof: the organization's token was found in DNS at
  `_<slug>-join.<domain>`. `joining_enabled` is a member's decision. They are
  kept apart so publishing a record never opens an organization by itself;
  `mark_verified` sets only the first. A claim admits people only when both
  hold (`Lagrange.Accounts.DomainJoining`).

  Placed like `Lagrange.Accounts.Membership`: no `multitenancy` block, `tenant_id`
  a plain attribute. The claim is read by somebody in no organization yet.

  The token is minted by `Lagrange.ChallengeToken`, and is readable because the
  member has to publish it.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  alias Lagrange.Accounts.Checks
  alias Lagrange.Accounts.EmailDomainClaim.Changes
  alias Lagrange.Accounts.EmailDomainClaim.Validations

  # The label a member publishes the token at. Not `_<slug>-challenge`, which
  # proves a hostname: one record must not answer
  # both questions.
  @old_join_label "_axonn-join"

  postgres do
    table("email_domain_claims")

    custom_indexes do
      index([:tenant_id, :id], name: "email_domain_claims_tenant_id_id_index", concurrently: true)
      index([:claimed_by_id], name: "email_domain_claims_claimed_by_id_index")

      # `joinable_for_domain` asks by domain alone, and the identity's leading
      # column is the organization.
      index([:domain], name: "email_domain_claims_by_domain")
    end
  end

  policies do
    # The organization is input on both: an attribute on the create, the
    # argument on the read.
    policy action([:claim, :for_tenant]) do
      authorize_if({Checks.ProductAllows, member: Checks.ActorIsOrganizationMember})
    end

    # The organization is a property of the persisted row, not of the input.
    policy action([:set_joining, :release]) do
      authorize_if({Checks.ProductAllows, member: Checks.ActorIsMemberOfClaimsOrganization})
    end

    # Platform-side only. The sweeps and `Lagrange.Accounts.DomainJoining` run
    # `authorize?: false`; anything arriving here with an actor is a surface,
    # and a surface must not promote a claim or read another organization's
    # tokens.
    policy action([:read, :mark_verified, :unverified_before, :joinable_for_domain]) do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "a claim is reached through the organization named in the action's " <>
        "input or on the persisted row, graded by membership checks rather " <>
        "than a tenant_id filter; its platform-side reads forbid every actor"
    )
  end

  tenant_content do
    key(:tenant_id)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :domain, :ci_string do
      allow_nil?(false)
      public?(true)
    end

    attribute :verification_token, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :verified_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    attribute :joining_enabled, :boolean do
      allow_nil?(false)
      default(false)
      public?(true)
    end

    # What the verification window is measured from.
    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :claimed_by, Lagrange.Accounts.User do
      allow_nil?(false)
      public?(true)
      attribute_writable?(false)
    end
  end

  actions do
    read :read do
      description("Every claim. Platform-side only; a member reads `for_tenant`.")
      primary?(true)
    end

    read :for_tenant do
      description("One organization's claims, by domain, with each one's token and state.")

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id)))
      prepare(build(sort: [domain: :asc]))
    end

    read :unverified_before do
      description("""
      Claims still unproven that were made before `cutoff`. Read by both
      sweeps: with a cutoff of now it is every pending claim, with a cutoff of
      now minus the window it is every expired one.
      """)

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
      end

      filter(expr(is_nil(verified_at) and inserted_at < ^arg(:cutoff)))
      prepare(build(sort: [inserted_at: :asc]))
    end

    read :joinable_for_domain do
      description("""
      The claims on one domain that are both verified and joining-enabled: the
      organizations a person holding a confirmed address there may be offered.
      """)

      argument :domain, :ci_string do
        allow_nil?(false)
      end

      filter(
        expr(domain == ^arg(:domain) and not is_nil(verified_at) and joining_enabled == true)
      )
    end

    create :claim do
      description("""
      Claims an email domain for an organization. The domain must be the tail
      of the acting member's own confirmed address. The claim starts
      unverified, with joining off and a fresh token to publish.
      """)

      accept([:tenant_id, :domain])

      change(Changes.NormalizeJoinDomain)
      change(Changes.SetClaimant)
      change(Changes.MintJoinToken)
      validate(Validations.OwnConfirmedDomain)
      # Nobody joins the house tenant by domain.
      validate(Lagrange.Accounts.Validations.HouseAdmitsOperatorAccounts)
    end

    update :mark_verified do
      description("""
      Records that the claim's own token was found at its label. Sets
      `verified_at` and nothing else: it does not turn joining on.
      """)

      accept([])
      require_atomic?(false)
      change(set_attribute(:verified_at, &DateTime.utc_now/0))
    end

    update :set_joining do
      description("""
      Turns automatic joining on or off. On an unverified claim this is stored
      and admits nobody until the claim is proved.
      """)

      accept([])
      require_atomic?(false)

      argument :enabled, :boolean do
        allow_nil?(false)
      end

      change(set_attribute(:joining_enabled, arg(:enabled)))
    end

    destroy :release do
      description("""
      Removes a claim. Nobody is admitted through it afterwards; the members it
      admitted stay members.
      """)

      require_atomic?(false)
    end
  end

  identities do
    # Per organization, not global: the first organization to type a domain
    # must not hold it against its real owner.
    identity(:unique_claim, [:tenant_id, :domain])
  end

  @doc "The label the token is published under."
  @spec join_label() :: String.t()
  def join_label, do: "_#{Lagrange.Config.product_slug()}-join"

  @doc "The full name a member publishes the TXT record at."
  @spec join_name(String.t() | Ash.CiString.t()) :: String.t()
  def join_name(domain), do: join_label() <> "." <> to_string(domain)

  @doc false
  @spec join_names(String.t() | Ash.CiString.t()) :: [String.t()]
  def join_names(domain),
    do: Enum.uniq([join_name(domain), @old_join_label <> "." <> to_string(domain)])
end
