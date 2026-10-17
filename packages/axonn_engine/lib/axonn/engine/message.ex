defmodule Axonn.Engine.Message do
  @moduledoc """
  Every sentence a person sends in a conversation, once.

  A sentence can become a directive, a run, a revision, a held brief, or
  nothing. This row is the one place its fate is read from; the destination
  records name it (`message_id`), so a new destination adds a column there and
  changes nothing here.

  ## The fate is written, not derived

  The action that decides a sentence settles its message in the same
  transaction (`Axonn.Engine.MessageFate` says why a calculation could not).
  Every message is born `pending`. Two moves undo something the person saw, so
  only one caller may make each, named in the changeset context
  (`settled_by:`):

  - `absorbed` -> `handed_back` only from `Variant.Edit.withdraw` ("Not this");
  - `held` -> `pending` only from `Pause.send_now/3`: the held record is the one
    delivered, not a second send;
  - `answered` -> `pending` only from `Conversation.send_anyway/3`
    (`studio/FR-288`).

  ## Isolation

  `tenant_id` is a plain column and isolation rests on policies, as on
  `Axonn.Engine.Thread`. A create is checked against the thread's owner
  (`Axonn.Scope.Checks.OwnsParent`), not the supplied `tenant_id`.

  `variant_id` (a product's) and `environment_id` (the workspace's) are plain
  columns, not `belongs_to`: a cross-domain edge in the domain graph, and nothing
  reads through them from here.
  """
  use Ash.Resource,
    domain: Axonn.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    extensions: [AshStateMachine, Axonn.Resource, Axonn.Resource.OperatorAccess],
    authorizers: [Ash.Policy.Authorizer],
    notifiers: [Ash.Notifier.PubSub]

  alias Axonn.Engine.AddresseeKind
  alias Axonn.Engine.MessageFate
  alias Axonn.Engine.Role

  # The two moves only one caller may make, keyed by the fate being left.
  @restricted %{
    absorbed: {:handed_back, :withdraw},
    held: {:pending, :send_now},
    answered: {:pending, :send_anyway}
  }

  postgres do
    table("engine_messages")

    references do
      reference(:thread, on_delete: :delete)
      reference(:run, on_delete: :nilify)
      reference(:gate, on_delete: :nilify)
    end

    custom_indexes do
      index([:tenant_id, :id], name: "engine_messages_tenant_id_id_index", concurrently: true)
      index([:gate_id], name: "engine_messages_gate_id_index")
      index([:run_id], name: "engine_messages_run_id_index")

      # `:for_thread` is read on every mount of a conversation.
      index([:thread_id, :id], name: "engine_messages_by_thread")
      index([:addressee_kind, :addressee_ref], name: "engine_messages_by_addressee")

      # `:held` is read when a run ends, to start the oldest held brief.
      # Partial, because held rows are a handful beside every other sentence.
      index([:thread_id, :inserted_at],
        name: "engine_messages_held_by_thread",
        where: "fate = 'held'"
      )

      # A run's suggestion sets are matched to the sentences that took them on
      # every read of the run.
      index([:suggestion_id],
        name: "engine_messages_by_suggestion",
        where: "suggestion_id IS NOT NULL"
      )
    end
  end

  state_machine do
    initial_states([:pending])
    default_initial_state(:pending)
    state_attribute(:fate)

    transitions do
      transition(:settle,
        from: :pending,
        to: [:delivered, :undelivered, :absorbed, :handed_back, :held, :started, :answered]
      )

      transition(:settle, from: :held, to: [:started, :handed_back, :pending])
      transition(:settle, from: :absorbed, to: :handed_back)
      transition(:settle, from: :answered, to: :pending)
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:create) do
      authorize_if(
        {Axonn.Scope.Checks.OwnsParent, parent: Axonn.Engine.Thread, attribute: :thread_id}
      )
    end

    policy action_type(:update) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  # Studios showing the conversation hear a sentence was sent, moved or read, so a
  # worker's delivery reaches a watching transcript. The topic
  # `"studio:<tenant_id>:conversation:<thread_id>"` is spelled here, since
  # calling the studio's topic builder would be a domain-graph edge.
  # Ash sends it after the commit.
  pub_sub do
    module(Phoenix.PubSub)
    name(Application.compile_env(:axonn_engine, [Axonn.Engine, :pubsub], Axonn.Engine.PubSub))
    prefix("studio")
    transform(&__MODULE__.announcement/1)

    publish(:send, [:tenant_id, "conversation", :thread_id])
    publish(:settle, [:tenant_id, "conversation", :thread_id])
    publish(:interpret, [:tenant_id, "conversation", :thread_id])
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    # The person's words, as typed. Every destination record this one links to
    # copies them, and they must agree.
    attribute :body, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, trim?: false)
    end

    # What a brief carries besides its words -- breadth, method -- so a held
    # brief starts with what it was submitted with after a reload.
    attribute(:options, :map, public?: true)

    attribute :addressee_kind, AddresseeKind do
      allow_nil?(false)
      public?(true)
    end

    # True when the person chose the addressee (the chip, or the element panel
    # over one design), false when the precedence chose it.
    attribute :explicit?, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    attribute(:role, Role, public?: true)
    attribute(:variant_id, :uuid, public?: true)
    attribute(:environment_id, :uuid, public?: true)

    attribute :addressee_ref, :uuid do
      public?(true)
      description("The addressee's referent, read by its kind's owner (`agents/FR-437`).")
    end

    attribute :fate, MessageFate do
      allow_nil?(false)
      public?(true)
      default(:pending)
    end

    # The verb and arguments a design's reader took the sentence as.
    # Nil for every addressee that is not interpreted.
    attribute(:interpretation, :map, public?: true)

    attribute(:settled_at, :utc_datetime_usec, public?: true)

    # One send can reach several addressees, a row each (`studio/FR-277`).
    # `send_id` is shared by every row one send wrote; `lines` are the
    # zero-based lines of that send this row's `body` carries, ascending. Both
    # are nil on a send with no mention and on rows written before them, and
    # the transcript draws such a row as a send of its own (`studio/FR-279`).
    attribute(:send_id, :uuid, public?: true)
    attribute(:lines, {:array, :integer}, public?: true)

    attribute :suggestion_id, :uuid do
      public?(true)
      description("The set of suggestions this sentence was taken from; nil when typed.")
    end

    attribute :suggestion_index, :integer do
      public?(true)
      constraints(min: 0)
      description("The taken item's index in its set (`studio/FR-289`).")
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :thread, Axonn.Engine.Thread do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    belongs_to :run, Axonn.Engine.Run do
      public?(true)
      attribute_writable?(true)
    end

    belongs_to :gate, Axonn.Engine.Gate do
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    read :read do
      description("Sentences of the caller's tenant, one or many, unordered.")
      primary?(true)
    end

    create :send do
      description("""
      Records a sentence the person sent, with the addressee it resolved to.
      It starts `pending`; the destination that takes it settles it.
      """)

      accept([
        :tenant_id,
        :thread_id,
        :body,
        :options,
        :addressee_kind,
        :explicit?,
        :run_id,
        :role,
        :gate_id,
        :addressee_ref,
        :send_id,
        :lines,
        :suggestion_id,
        :suggestion_index
      ])

      # A brief edited back into the composer while something else was typed: the
      # typed one is held in the edited one's place, so the held order (by
      # `inserted_at`, set only here) does not move.
      argument(:held_since, :utc_datetime_usec)
      argument(:addressee, :term)
      argument(:variant_id, :uuid)
      argument(:environment_id, :uuid)

      change(Axonn.Engine.Changes.ResolveAddressee)

      change(fn changeset, _context ->
        case Ash.Changeset.get_argument(changeset, :held_since) do
          nil -> changeset
          at -> Ash.Changeset.force_change_attribute(changeset, :inserted_at, at)
        end
      end)
    end

    update :settle do
      description("""
      Moves the sentence to the fate its destination decided. A move the fate's
      transitions do not allow is refused. Leaving `absorbed` for `handed_back`
      needs `settled_by: :withdraw` in the context, leaving `held` for
      `pending` needs `settled_by: :send_now`, and leaving `answered` for
      `pending` needs `settled_by: :send_anyway`.
      """)

      # Not atomic: the target is an argument checked against the transitions
      # inside a change, which the atomic upgrade cannot express.
      require_atomic?(false)
      accept([])

      argument :fate, MessageFate do
        allow_nil?(false)
      end

      change(fn changeset, _context ->
        target = Ash.Changeset.get_argument(changeset, :fate)

        case restricted_caller(changeset, target) do
          nil ->
            changeset
            |> AshStateMachine.transition_state(target)
            |> Ash.Changeset.force_change_attribute(:settled_at, Axonn.Engine.Clock.now())

          caller ->
            Ash.Changeset.add_error(changeset,
              field: :fate,
              message: "only %{caller} may move a message from %{from} to %{to}",
              vars: [caller: caller, from: changeset.data.fate, to: target]
            )
        end
      end)
    end

    update :interpret do
      description("""
      Records the verb and arguments a design's reader took the sentence as, so
      the transcript can say what was understood after a reload.
      """)

      accept([])

      argument :interpretation, :map do
        allow_nil?(false)
      end

      change(set_attribute(:interpretation, arg(:interpretation)))
    end

    read :for_thread do
      description("Every sentence of one conversation, oldest first.")

      argument :thread_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(thread_id == ^arg(:thread_id)))
      prepare(build(sort: [id: :asc]))
    end

    read :for_addressee do
      description("The sentences to one addressee, by kind and reference, oldest first.")

      argument :addressee_kind, Axonn.Engine.AddresseeKind do
        allow_nil?(false)
      end

      argument :addressee_ref, :uuid do
        allow_nil?(false)
      end

      filter(
        expr(addressee_kind == ^arg(:addressee_kind) and addressee_ref == ^arg(:addressee_ref))
      )

      prepare(build(sort: [id: :asc]))
    end

    read :held do
      description("""
      The briefs held in one conversation while a run works, oldest first: the
      order they start in.
      """)

      argument :thread_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(thread_id == ^arg(:thread_id) and fate == :held))
      prepare(build(sort: [inserted_at: :asc, id: :asc]))
    end
  end

  @doc """
  What the studio is told when a message is sent or settles:
  `{:message_changed, %{conversation_id:, message_id:, fate:}}`.
  """
  @spec announcement(Ash.Notifier.Notification.t()) :: {:message_changed, map()}
  def announcement(%Ash.Notifier.Notification{data: message}) do
    {:message_changed,
     %{conversation_id: message.thread_id, message_id: message.id, fate: message.fate}}
  end

  # The caller a move needs when the changeset is not from it, or nil when the
  # move is open to this caller. Moves the transitions refuse are not answered
  # here; `transition_state/2` refuses them.
  defp restricted_caller(changeset, to) do
    case Map.get(@restricted, changeset.data.fate) do
      {^to, caller} -> if changeset.context[:settled_by] != caller, do: caller
      _ -> nil
    end
  end
end
