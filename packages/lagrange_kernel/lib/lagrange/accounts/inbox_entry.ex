defmodule Lagrange.Accounts.InboxEntry do
  @moduledoc """
  One in-app notification in a person's inbox for one organization
  (`accounts/FR-087`): its subject, what it is about, its title, body and
  action (`accounts/FR-042`), and when it was read. A notification with a
  case key replaces the person's entry for that subject and case and marks
  it unread; without one it adds an entry.

  `keep` is the platform's write, made by the in-app channel adapter with
  `authorize?: false`; no actor may call it. A person lists, counts and
  marks only their own entries in the bound organization (`accounts/FR-088`).
  After each committed write the new unread count, with a kept entry, goes
  out on `topic/2` (`accounts/FR-089`); a live view follows it with
  `subscribe/2`. Read entries are pruned after `config :lagrange_kernel,
  Lagrange.Accounts, notification_inbox_retention_days:`, 180 days by default
  (`platform/FR-026`); unread ones stay.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource, AshOban]

  @retention_days 180

  @type t :: %__MODULE__{}

  postgres do
    table("inbox_entries")

    references do
      reference(:user, on_delete: :delete)
    end

    custom_indexes do
      index([:tenant_id, :id], name: "inbox_entries_tenant_id_id_index", concurrently: true)
      index([:tenant_id, :user_id, :updated_at, :id], concurrently: true)

      index([:tenant_id, :user_id],
        name: "inbox_entries_unread_index",
        where: "read_at IS NULL",
        concurrently: true
      )

      index([:read_at], all_tenants?: true, where: "read_at IS NOT NULL", concurrently: true)
      index([:user_id], all_tenants?: true, concurrently: true)
    end
  end

  policies do
    bypass AshOban.Checks.AshObanInteraction do
      authorize_if(action(:prune_expired))
    end

    policy action(:keep) do
      forbid_if(always())
    end

    # The actor's own entries in the organization the scope is bound to.
    policy action_type([:read, :update]) do
      forbid_unless(expr(tenant_id == ^context(:tenant_id)))
      authorize_if(expr(user_id == ^actor(:id)))
    end

    # Each runs its read or write as the actor, under the policy above.
    policy action([:mark_all_read, :unread_count]) do
      authorize_if(actor_present())
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  oban do
    scheduled_actions do
      schedule :prune, "37 4 * * *" do
        action(:prune_expired)
        queue(:maintenance)
        max_attempts(3)
        actor_persister(:none)
        worker_module_name(Lagrange.Accounts.InboxEntry.AshOban.ActionWorker.Prune)
      end
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :subject, :atom do
      allow_nil?(false)
      public?(true)
    end

    attribute :subject_ref, :string do
      allow_nil?(true)
      public?(true)
      description("What the notification is about, as its sender names it.")
    end

    attribute :case_key, :string do
      allow_nil?(true)
      public?(true)
      description("Entries of one person with the same subject and case key are one entry.")
    end

    attribute :title, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :body, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :action, :map do
      allow_nil?(true)
      public?(true)
      description("A label and a URL the entry opens (`accounts/FR-042`).")
    end

    attribute :read_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :user, Lagrange.Accounts.User do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  identities do
    # Nulls are distinct: an entry without a case key never merges.
    identity(:one_entry_per_case, [:user_id, :subject, :case_key])
  end

  actions do
    read :read do
      description(
        "Inbox entries, filtered by the read policy to the actor's own in the bound organization."
      )

      primary?(true)
      # `mark_all_read` streams its bulk update over this read, as the
      # default read it replaced allowed.
      pagination(keyset?: true, required?: false)
    end

    create :keep do
      description("Keeps one notification in the recipient's inbox, unread.")
      accept([:user_id, :subject, :subject_ref, :case_key, :title, :body, :action])
      upsert?(true)
      upsert_identity(:one_entry_per_case)
      upsert_fields([:subject_ref, :title, :body, :action, :read_at, :updated_at])
      change(set_attribute(:read_at, nil))
      change({Lagrange.Accounts.InboxEntry.Broadcast, entry?: true})
    end

    read :inbox do
      description("The actor's entries in the bound organization, newest first.")
      prepare(build(sort: [updated_at: :desc, id: :desc]))
      pagination(keyset?: true, default_limit: 20)
    end

    update :mark_read do
      description("Marks one of the actor's entries read.")
      accept([])
      # The broadcast runs after the transaction, which an atomic write has
      # no hook for.
      require_atomic?(false)
      change(set_attribute(:read_at, &DateTime.utc_now/0))
      change({Lagrange.Accounts.InboxEntry.Broadcast, entry?: false})
    end

    action :mark_all_read do
      description("Marks every unread entry of the actor in the bound organization read.")
      run(Lagrange.Accounts.InboxEntry.MarkAllRead)
    end

    action :unread_count, :integer do
      description("The actor's unread entries in the bound organization.")
      run(Lagrange.Accounts.InboxEntry.UnreadCount)
    end

    destroy :prune do
      description("Removes the entries read before `cutoff`; unread entries stay.")

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
        default(&__MODULE__.prune_cutoff/0)
      end

      change(filter(expr(not is_nil(read_at) and read_at < ^arg(:cutoff))))
    end

    action :prune_expired do
      description("Runs `:prune` at the retention age; the `:prune` schedule calls it.")
      run(Lagrange.Resource.Actions.Prune)
    end
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    # The prune runs over every organization.
    global?(true)
  end

  @doc "The time before which read entries are pruned."
  @spec prune_cutoff() :: DateTime.t()
  def prune_cutoff do
    days =
      Lagrange.Config.get_env(:lagrange_kernel, Lagrange.Accounts, [])[
        :notification_inbox_retention_days
      ] || @retention_days

    DateTime.add(DateTime.utc_now(), -days * 24 * 60 * 60, :second)
  end

  @doc "The topic a person's inbox writes in one organization go out on (`accounts/FR-089`)."
  @spec topic(Ash.UUID.t(), Ash.UUID.t()) :: String.t()
  def topic(tenant_id, user_id),
    do: Lagrange.Tenancy.topic(tenant_id) <> ":user:#{user_id}:notifications"

  @doc """
  Subscribes the calling live view to `topic/2`. Only a live view calls it
  (`platform/FR-120`): PubSub drops messages on a restart.
  """
  @spec subscribe(Ash.UUID.t(), Ash.UUID.t()) :: :ok | {:error, term()}
  def subscribe(tenant_id, user_id),
    do: Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), topic(tenant_id, user_id))
end
