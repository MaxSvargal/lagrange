defmodule Lagrange.Engine.Thread do
  @moduledoc """
  A durable conversation scoped to exactly one project.

  Unlike a Studio session, a thread outlives connections, so nothing here ties
  it to a socket, a session or a user's presence.

  ## Soft delete

  Deleting a thread with a run in flight must cancel that run, and the run
  record must stay inspectable as `cancelled`. A hard delete would cascade or
  be refused by a foreign key, so `:soft_delete` transitions to `:deleted`.
  The cancellation is `Lagrange.Engine.Changes.CancelThreadRuns`, run **after** the
  delete commits; that module records why.

  `uuid_v7_primary_key` is time-ordered, so ordered history needs no sequence
  column.
  """
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    extensions: [AshStateMachine, Lagrange.Resource, Lagrange.Resource.OperatorAccess],
    authorizers: [Ash.Policy.Authorizer]

  @project Lagrange.Engine.Workspace.project()

  postgres do
    table("engine_threads")

    custom_indexes do
      index([:tenant_id, :id], name: "engine_threads_tenant_id_id_index", concurrently: true)
      # A project's threads are listed on every visit, and `project_id` has no
      # index of its own: without this the list scans every thread.
      index([:project_id], name: "engine_threads_by_project")
      index([:inserted_at], name: "engine_threads_inserted_at_index", concurrently: true)
      index([:forked_from_thread_id], name: "engine_threads_by_fork_source")
    end
  end

  state_machine do
    initial_states([:active])
    default_initial_state(:active)

    transitions do
      transition(:soft_delete, from: :active, to: :deleted)
    end
  end

  # Rows belong to one tenant; the read policy above enforces it, and
  # `Lagrange.Resource.Verifiers.TenantIsolation` checks that.
  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  policies do
    # The platform-admin bypass, reachable only by an actor that names itself an
    # admin, is prepended by `Lagrange.Resource.OperatorAccess`.
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    # ⚠️ NOT `authorize_if(expr(tenant_id == ^context(:tenant_id)))`.
    #
    # On a create, `tenant_id` is caller input; comparing it with the scope says
    # nothing about the **project**, and a thread on another tenant's project is
    # a cross-tenant read of everything its runs produce. The project's owner is
    # persisted, so a check reads it.
    policy action_type(:create) do
      authorize_if(
        {Lagrange.Scope.Checks.OwnsParent,
         parent: @project, attribute: :project_id, owner: :owner_ref}
      )
    end

    # Update acts on a persisted row, so a filter expression is correct here:
    # `tenant_id` comes from the row rather than from input.
    policy action_type([:update, :destroy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    # Not a schema selector: stored so admission and fairness can count across a
    # tenant without joining through the project.
    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    # Presentation only; nothing here branches on it.
    attribute(:title, :string, public?: true)

    attribute(:deleted_at, :utc_datetime_usec, public?: true)

    # `studio/FR-590`: archived conversations leave the rail's reads.
    attribute(:archived_at, :utc_datetime_usec, public?: true)

    # The fork point (`agents/FR-443`). Plain uuids, no foreign key: a fork
    # stays readable when its source is deleted.
    attribute(:forked_from_thread_id, :uuid, public?: true)
    attribute(:forked_from_run_id, :uuid, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    # Exactly one project. The project's `owner_ref` is the tenant
    # id, which is what `Checks.OwnsParent` reads.
    belongs_to :project, Lagrange.Engine.HostProject do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    has_many :runs, Lagrange.Engine.Run do
      destination_attribute(:thread_id)
      public?(true)
    end
  end

  actions do
    read :read do
      description("Every conversation the caller's tenant can see, soft-deleted ones included.")
      primary?(true)
      # Optional: the admin's thread list pages it.
      pagination(offset?: true, keyset?: true, required?: false, countable: true)
    end

    read :active do
      description("""
      Conversations that have not been soft-deleted.
      """)

      filter(expr(state == :active))
    end

    # Like `RunEvent.for_run`, and excludes soft-deleted threads as `:active` does.
    read :for_project do
      description("""
      The active conversations of one project, oldest first, which is what the
      Studio rail lists. Soft-deleted conversations are excluded, because a deleted
      conversation has nothing to show.
      """)

      argument :project_id, :uuid do
        allow_nil?(false)
      end

      filter(
        expr(project_id == ^arg(:project_id) and state == :active and is_nil(archived_at))
      )
      prepare(build(sort: [inserted_at: :asc]))
    end

    read :for_projects do
      description("""
      `:for_project` over several projects in one read: their active
      conversations, oldest first. What the Studio rail lists when it builds
      every project at once.
      """)

      argument :project_ids, {:array, :uuid} do
        allow_nil?(false)
      end

      filter(
        expr(project_id in ^arg(:project_ids) and state == :active and is_nil(archived_at))
      )

      prepare(build(sort: [inserted_at: :asc]))
    end

    read :archived_for_projects do
      description("The archived, undeleted conversations of several projects, newest archive first.")

      argument :project_ids, {:array, :uuid} do
        allow_nil?(false)
      end

      filter(
        expr(project_id in ^arg(:project_ids) and state == :active and not is_nil(archived_at))
      )

      prepare(build(sort: [archived_at: :desc]))
    end

    create :open do
      description("""
      Opens a conversation, with or without a title. An untitled one is supported:
      a person opening a conversation has not necessarily been offered a name field.
      """)

      accept([:tenant_id, :project_id, :title])
    end

    create :fork do
      description("""
      Opens a conversation forked from `source_thread_id` at its run
      `source_run_id` (`agents/FR-443`). The run must belong to that thread,
      in the same tenant and project.
      """)

      accept([:tenant_id, :project_id, :title])

      argument :source_thread_id, :uuid do
        allow_nil?(false)
      end

      argument :source_run_id, :uuid do
        allow_nil?(false)
      end

      change(Lagrange.Engine.Changes.ForkFrom)
    end

    # A rename refuses a blank title, and the rule is scoped to `:rename` alone.
    #
    # ⚠️ **`:open` must keep accepting an untitled conversation**:
    # the studio's `create_conversation(scope, project_id, nil)` is supported,
    # so a resource-level validation would refuse conversations it creates.
    #
    # ⚠️ **No identity on `[:project_id, :title]`**: Ash reports a composite
    # identity's violation against its first field, so a duplicate would be
    # refused naming `project_id`. Duplicate titles stay allowed.
    #
    # `present/1` refuses `nil`, and Ash's `:string` casts `""` to `nil`, so
    # both are one field-scoped refusal on `:title`.
    update :rename do
      description("""
      Sets the title and refuses a blank one. The rule is scoped to this action
      rather than to the resource, because `:open` must keep accepting an untitled
      conversation.
      """)

      accept([:title])
      validate(present(:title))
    end

    update :archive do
      description("Takes the conversation out of the rail; nothing is deleted (`studio/FR-590`).")
      accept([])
      change(set_attribute(:archived_at, &Lagrange.Engine.Clock.now/0))
    end

    update :unarchive do
      description("Returns an archived conversation to the rail (`studio/FR-591`).")
      accept([])
      change(set_attribute(:archived_at, nil))
    end

    update :soft_delete do
      description("""
      Marks the conversation deleted, stamps `deleted_at`, and cancels the runs
      still on it. The row stays, so everything that references the conversation
      still resolves.
      """)

      # ⚠️ `require_atomic? false` is genuinely needed: `AshStateMachine`'s
      # transition validation reads the current state off the record, and the
      # timestamp below is set in the same action.
      require_atomic?(false)
      change(transition_state(:deleted))
      change(set_attribute(:deleted_at, &Lagrange.Engine.Clock.now/0))
      change(Lagrange.Engine.Changes.CancelThreadRuns)
    end
  end

  # The admin's thread list shows how many runs a
  # conversation had and how the latest one ended, and filters on it.
  aggregates do
    count :run_count, :runs do
      public?(true)
    end

    first :last_run_state, :runs, :state do
      sort(inserted_at: :desc)
      public?(true)
    end
  end
end
