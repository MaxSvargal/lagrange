defmodule Lagrange.Accounts.MessengerLink do
  @moduledoc """
  A person's link to one messenger chat (`accounts/FR-040`, `accounts/FR-043`):
  one row per person and channel. `offer` issues a one-time token, `link`
  spends it and records the chat's address, `disable` stops delivery there.
  Linked means an address and no `disabled_at`.

  The token is stored only as its hash; the plain token is returned once in
  `offer`'s `__metadata__.token`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  alias Lagrange.Accounts.MessengerLink.Changes

  @token_lifetime_seconds 15 * 60

  postgres do
    table("messenger_links")

    references do
      reference(:user, on_delete: :delete)
    end
  end

  policies do
    policy action(:offer) do
      authorize_if(relating_to_actor(:user))
    end

    policy action([:mine, :disable]) do
      authorize_if(relates_to_actor_via(:user))
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "a chat reaches a person for every organization they belong to, like a passkey " <>
        "(see Lagrange.Accounts.Passkey); the owner policy is the boundary"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :channel, :atom do
      allow_nil?(false)
      public?(true)
    end

    attribute :address, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :token_hash, :binary do
      allow_nil?(true)
      sensitive?(true)
    end

    attribute :token_expires_at, :utc_datetime_usec do
      allow_nil?(true)
    end

    attribute :linked_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    attribute :disabled_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    attribute :disabled_reason, :atom do
      allow_nil?(true)
      public?(true)
      constraints(one_of: [:blocked, :stopped, :unlinked])
    end
  end

  relationships do
    belongs_to :user, Lagrange.Accounts.User do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    create :offer do
      description(
        "Issues the acting person a one-time token for linking a chat on `channel`, valid " <>
          "for 15 minutes; any chat already linked stays until a new one is. The token is " <>
          "in `__metadata__.token` of the result and nowhere else."
      )

      accept([:channel])
      change(set_attribute(:user_id, actor(:id)))
      change({Changes.IssueToken, lifetime: @token_lifetime_seconds})

      upsert?(true)
      upsert_identity(:one_per_channel)
      upsert_fields([:token_hash, :token_expires_at])
    end

    update :link do
      description(
        "Spends an unexpired token and makes `address` the person's chat on the channel, " <>
          "replacing any earlier one, and switches the product's urgent subjects on there."
      )

      require_atomic?(false)
      accept([])

      argument :token, :string do
        allow_nil?(false)
        sensitive?(true)
      end

      argument :address, :string do
        allow_nil?(false)
      end

      change(Changes.Link)
      change(Changes.Broadcast)
    end

    update :disable do
      description(
        "Stops delivery to the linked chat: the person unlinked it, sent /stop, or blocked the bot."
      )

      require_atomic?(false)
      accept([])

      argument :reason, :atom do
        allow_nil?(false)
        constraints(one_of: [:blocked, :stopped, :unlinked])
      end

      change(set_attribute(:disabled_at, &DateTime.utc_now/0))
      change(set_attribute(:disabled_reason, arg(:reason)))
      change(Changes.Broadcast)
    end

    read :mine do
      description("The acting person's messenger links.")
      filter(expr(user_id == ^actor(:id)))
    end

    read :by_token do
      description(
        "The link a token was issued for, by the token's hash. Read by the bot's handler."
      )

      get?(true)

      argument :channel, :atom do
        allow_nil?(false)
      end

      argument :token_hash, :binary do
        allow_nil?(false)
      end

      filter(expr(channel == ^arg(:channel) and token_hash == ^arg(:token_hash)))
    end

    read :at_address do
      description(
        "Every enabled link to one chat. Read by the bot's handler and the channel port."
      )

      argument :channel, :atom do
        allow_nil?(false)
      end

      argument :address, :string do
        allow_nil?(false)
      end

      filter(
        expr(channel == ^arg(:channel) and address == ^arg(:address) and is_nil(disabled_at))
      )
    end

    read :enabled_for do
      description(
        "One person's enabled links. Read by the notification path, which has no actor."
      )

      argument :user_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(user_id == ^arg(:user_id) and not is_nil(address) and is_nil(disabled_at)))
    end
  end

  identities do
    identity(:one_per_channel, [:user_id, :channel])
  end

  validations do
    validate({Lagrange.Accounts.Validations.Declared, field: :channel, among: :channels})
  end

  @doc "The PubSub topic a person's link changes are broadcast on (`accounts/FR-040`)."
  @spec topic(Ash.UUID.t()) :: String.t()
  def topic(user_id), do: "messenger_link:#{user_id}"

  @spec hash_token(String.t()) :: binary()
  def hash_token(token), do: :crypto.hash(:sha256, token)
end
