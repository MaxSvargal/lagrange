defmodule Axonn.Assets.Asset do
  @moduledoc """
  One file a project holds that is not code: what it is called, what its bytes
  turned out to be, where they live, and how it came to exist.

  ## Two states, because the failure is real

  `:reserved` then `:stored`. The row and the bytes live in two systems and fail
  independently, and an asset whose bytes never landed is never presented. A
  sweep asks for `:reserved` rows by name, and `:for_project` filters them out
  at the resource rather than in a LiveView.

  ⚠️ A crash between the two writes leaves a `:reserved` row whose object may not
  exist: deliberate, because it is *in the database* where a sweep can find it.

  ## `origin` is the platform's word

  No action accepts `origin`: an action that takes it is one a request can lie
  to. Each provenance has its own create action that sets it; a generated
  asset also records its `prompt`, its `model_ref` and, for an edit, the
  asset it was made from (`assets/FR-011`), which only `:reserve_generated`
  writes.

  ## ⚠️ `media_type`, not `content_type`

  The name is the rule: the column is only ever what
  `Axonn.Storage.Content.media_type/1` derived from the leading bytes, never a
  client header. `filename` is display only and decides nothing.

  ## `key` is derived and is on no accept list

  See `Axonn.Assets.Changes.DeriveKey`. A row without a key is one nothing can
  ever fetch or clean up, hence `allow_nil?: false`.

  ## `tenant_id` is a plain column and the policies are the isolation

  Rows live in the platform database because operator sweeps and capacity
  queries enumerate across tenants (the trade a hosted project records).
  Isolation rests on the multitenancy strategy plus these policies, so the create
  policy reads the **project's** owner rather than trusting the supplied `tenant_id`.
  """
  @project_table Application.compile_env!(:axonn, [__MODULE__, :project_table])

  use Ash.Resource,
    domain: Axonn.Assets,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Axonn.Resource, Axonn.Resource.OperatorAccess, AshOban]

  # Exported so a test can assert totality over them rather than restating the
  # list.
  @states [:reserved, :stored]
  @origins [:uploaded, :generated, :referenced]
  @abandoned_after_days 7

  @doc "When a reserved upload counts as abandoned (`assets/FR-017`): seven days ago."
  @spec abandoned_cutoff() :: DateTime.t()
  def abandoned_cutoff, do: DateTime.add(DateTime.utc_now(), -@abandoned_after_days, :day)

  @doc """
  The closed set of asset states.
  """
  @spec states() :: [atom()]
  def states, do: @states

  @doc """
  The closed set of provenances. Written by the creating action, never by a
  caller.
  """
  @spec origins() :: [atom()]
  def origins, do: @origins

  @doc false
  @spec project_table() :: String.t()
  def project_table, do: @project_table

  postgres do
    table("assets")

    custom_indexes do
      index([:tenant_id, :id], name: "assets_tenant_id_id_index", concurrently: true)
      index([:project_id], name: "assets_project_id_index", all_tenants?: true)
    end
  end

  policies do
    # The platform-admin bypass, reachable only by an actor that names itself an
    # admin, is prepended here by `Axonn.Resource.OperatorAccess`.
    #
    # ⚠️ `context(:tenant_id)`, not `actor(:tenant_id)`: `Axonn.Scope` always
    # puts the tenant in the context, but an actor only when `current_user` is set.

    bypass AshOban.Checks.AshObanInteraction do
      authorize_if(action(:sweep_abandoned))
    end

    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
      authorize_if(Axonn.Assets.Checks.PublishedInLibrary)
    end

    policy action([:publish, :withdraw]) do
      authorize_if(Axonn.Operators.Checks.ActorIsOperatorAccount)
    end

    # On a create there is no persisted row to filter against, so the project's
    # owner is what decides. See the check.
    policy action_type(:create) do
      authorize_if(
        {Axonn.Scope.Checks.OwnsParent,
         parent: Application.compile_env!(:axonn, [__MODULE__, :project_resource]),
         attribute: :project_id,
         owner: :owner_ref}
      )
    end

    policy action_type(:update) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:destroy) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  # This resource's rows belong to one tenant,
  # and the read policy above is the enforcement. The declaration is checked --
  # `Axonn.Resource.Verifiers.TenantIsolation` refuses to compile a resource
  # that claims this and has no policy a reader can grade as saying it.
  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  oban do
    scheduled_actions do
      schedule :sweep, "41 4 * * *" do
        action(:sweep_abandoned)
        queue(:hosting_reconcile)
        max_attempts(3)
        actor_persister(:none)
        worker_module_name(Axonn.Assets.Asset.AshOban.ActionWorker.Sweep)
      end
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    # A uuid rather than a declared relationship: the column is what the
    # contract can decide. The `belongs_to` is in the relationships block and
    # reaches the spec through `mix openspec.ash.sync`.
    attribute :project_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :origin, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: @origins)
    end

    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      default(:reserved)
      constraints(one_of: @states)
    end

    attribute :key, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, trim?: false)
    end

    attribute :filename, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, trim?: true)
    end

    attribute :media_type, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, trim?: true)
    end

    # ⚠️ Nilable, and the nil is the honest answer rather than a gap: a
    # `:reserved` row genuinely does not know its own size. `state` is what
    # distinguishes "not yet" from "unknown", which is why both exist.
    attribute(:byte_size, :integer, public?: true)
    attribute(:checksum, :string, public?: true)
    attribute(:stored_at, :utc_datetime_usec, public?: true)

    attribute(:prompt, :string, public?: true, constraints: [trim?: false])
    attribute(:model_ref, :string, public?: true)
    attribute(:derived_from_id, :uuid, public?: true)

    # The design variant whose document this is (`assets/FR-012`). A uuid, not
    # a `belongs_to`: the variant belongs to the design product.
    attribute(:variant_id, :uuid, public?: true)
    attribute(:poster_key, :string, public?: true)

    attribute(:upload_id, :string, public?: true)

    attribute(:collection, :string, public?: true)
    attribute(:published_at, :utc_datetime_usec, public?: true)
    attribute(:withdrawn_at, :utc_datetime_usec, public?: true)
    attribute(:declared_size, :integer, public?: true, constraints: [min: 0])

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :project, Axonn.Assets.HostProject do
      source_attribute(:project_id)
      attribute_writable?(false)
      define_attribute?(false)
      public?(true)
    end

    # ⚠️ Deliberately no `many_to_many :tags`: a scoped `load: [:tags]` answers
    # `[]` for a tagged asset, because `context(:tenant_id)` never reaches the
    # queries Ash issues for a relationship load, so the policy matches nothing.
    #
    # A relationship that silently answers "no tags" is worse than none: every
    # surface reading it renders a plausible lie. `Axonn.Assets.tags_by_asset/1`
    # works because each half is a top-level scoped read.
  end

  actions do
    read :read do
      description("Every asset the caller's tenant can see, complete or not.")
      primary?(true)
    end

    read :for_project do
      description("""
      The assets of one project that are actually available -- `:stored` only.
      A row whose bytes were never confirmed written is absent from this read
      rather than filtered out by its caller (`assets/FR-004`).
      """)

      argument :project_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_id == ^arg(:project_id) and state == :stored))
      prepare(build(sort: [inserted_at: :asc]))
    end

    read :library do
      description("""
      The open project's stored assets as the library shows them
      (`studio/FR-326`): newest first, narrowed to one kind and to a search
      over filenames and generation prompts, a page at a time.
      """)

      argument :project_id, :uuid do
        allow_nil?(false)
      end

      argument :kind, :atom do
        allow_nil?(false)
        default(:all)
        constraints(one_of: [:all, :uploaded, :generated, :designs, :images])
      end

      argument(:q, :string, allow_nil?: true, constraints: [trim?: false, allow_empty?: true])

      filter(expr(project_id == ^arg(:project_id) and state == :stored))
      prepare(Axonn.Assets.Preparations.Library)
      prepare(build(sort: [inserted_at: :desc, id: :desc]))
      pagination(offset?: true, default_limit: 60, required?: false, countable: false)
    end

    read :staff_library do
      description("""
      One collection of the staff library (`assets/FR-020`): the house
      tenant's stored assets published in it and not withdrawn, from every
      tenant, newest first.
      """)

      multitenancy(:bypass)

      argument :collection, :string do
        allow_nil?(false)
        constraints(min_length: 1)
      end

      filter(
        expr(
          collection == ^arg(:collection) and state == :stored and not is_nil(published_at) and
            is_nil(withdrawn_at)
        )
      )

      prepare(build(sort: [published_at: :desc, id: :desc]))
    end

    read :for_variant do
      description("The asset holding one design variant's document, in any state.")
      get?(true)

      argument :variant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(variant_id == ^arg(:variant_id)))
    end

    read :stored_any_tenant do
      description("""
      One stored asset by id, whatever its tenant. The tenant filter is
      bypassed on purpose, and the read policy still holds a caller that
      authorizes to its own tenant's rows and published library assets
      (`assets/FR-020`): a caller that reads across tenants otherwise does so
      with authorization off, after deciding the reader may see this asset
      (`assets/FR-009`).
      """)

      multitenancy(:bypass)
      get?(true)

      argument :id, :uuid do
        allow_nil?(false)
      end

      filter(expr(id == ^arg(:id) and state == :stored))
    end

    read :abandoned do
      description("""
      Reserved assets in every tenant whose upload was never confirmed by
      `cutoff`, oldest first, a batch at a time (`assets/FR-017`).
      """)

      multitenancy(:bypass)

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
        default(&__MODULE__.abandoned_cutoff/0)
      end

      filter(expr(state == :reserved and inserted_at < ^arg(:cutoff)))
      prepare(build(sort: [inserted_at: :asc], limit: 500))
    end

    action :sweep_abandoned do
      description("""
      Discards each `:abandoned` asset with its object; the `:sweep` schedule
      calls it.
      """)

      run(Axonn.Assets.Actions.SweepAbandoned)
    end

    create :reserve do
      description("""
      Records an asset a person uploaded, before its bytes are written. The row
      is `:reserved` until `:store` confirms what landed (`assets/FR-004`), and
      its provenance is set here rather than accepted (`assets/FR-003`).
      """)

      accept([:tenant_id, :project_id])

      argument :filename, :string do
        allow_nil?(false)
        constraints(min_length: 1, trim?: true)
      end

      # ⚠️ Derived from the bytes by `Axonn.Storage.Content.media_type/1`, never a
      # header. The bytes do not reach this action, so the *name* is the guard:
      # nothing downstream can mistake this column for a client's claim.
      argument :media_type, :string do
        allow_nil?(false)
        constraints(min_length: 1, trim?: true)
      end

      change(set_attribute(:filename, arg(:filename)))
      change(set_attribute(:media_type, arg(:media_type)))
      change(set_attribute(:origin, :uploaded))
      change(set_attribute(:state, :reserved))
      change(Axonn.Assets.Changes.DeriveKey)
    end

    create :reserve_upload do
      description("""
      Reserves an asset a person's browser uploads straight to the store
      (`assets/FR-016`): refuses a declared size over the asset ceiling, derives
      the key and starts its multipart upload. The media type is unknown until
      `:confirm_upload` reads the stored bytes.
      """)

      accept([:tenant_id, :project_id])

      argument :filename, :string do
        allow_nil?(false)
        constraints(min_length: 1, trim?: true)
      end

      argument :declared_size, :integer do
        allow_nil?(false)
        constraints(min: 1)
      end

      validate(Axonn.Assets.Validations.UnderCeiling)

      change(set_attribute(:filename, arg(:filename)))
      change(set_attribute(:declared_size, arg(:declared_size)))
      change(set_attribute(:media_type, "application/octet-stream"))
      change(set_attribute(:origin, :uploaded))
      change(set_attribute(:state, :reserved))
      change(Axonn.Assets.Changes.DeriveKey)
      change(Axonn.Assets.Changes.StartUpload)
    end

    update :confirm_upload do
      description("""
      Completes a direct upload and stores the asset from what the store holds
      (`assets/FR-016`): its size must equal the declared size, its media type
      is read from its leading bytes and its checksum by streaming it. A refused
      type deletes the object and names the reason.
      """)

      accept([])
      require_atomic?(false)
      transaction?(false)

      validate(attribute_equals(:state, :reserved))
      change(Axonn.Assets.Changes.ConfirmUpload)
    end

    create :reserve_referenced do
      description("""
      Records a file the platform kept from a reference because the file's own
      licence permits redistributing it (`design/FR-194`), before its bytes are
      written. Distinct from `:reserve` so the provenance is set by the action
      rather than accepted (`assets/FR-003`), and distinct from `:generated`
      because the work is the foundry's, not the platform's.
      """)

      accept([:tenant_id, :project_id])

      argument :filename, :string do
        allow_nil?(false)
        constraints(min_length: 1, trim?: true)
      end

      argument :media_type, :string do
        allow_nil?(false)
        constraints(min_length: 1, trim?: true)
      end

      change(set_attribute(:filename, arg(:filename)))
      change(set_attribute(:media_type, arg(:media_type)))
      change(set_attribute(:origin, :referenced))
      change(set_attribute(:state, :reserved))
      change(Axonn.Assets.Changes.DeriveKey)
    end

    create :reserve_generated do
      description("""
      Records an image the platform generated, before its bytes are written,
      with the prompt, the model and the asset it was made from
      (`assets/FR-011`). The provenance is set here rather than accepted
      (`assets/FR-003`).
      """)

      accept([:tenant_id, :project_id])

      argument :filename, :string do
        allow_nil?(false)
        constraints(min_length: 1, trim?: true)
      end

      argument :media_type, :string do
        allow_nil?(false)
        constraints(min_length: 1, trim?: true)
      end

      argument :prompt, :string do
        allow_nil?(false)
        constraints(min_length: 1, trim?: false)
      end

      argument :model_ref, :string do
        allow_nil?(false)
        constraints(min_length: 1)
      end

      argument(:derived_from_id, :uuid, allow_nil?: true)

      change(set_attribute(:filename, arg(:filename)))
      change(set_attribute(:media_type, arg(:media_type)))
      change(set_attribute(:prompt, arg(:prompt)))
      change(set_attribute(:model_ref, arg(:model_ref)))
      change(set_attribute(:derived_from_id, arg(:derived_from_id)))
      change(set_attribute(:origin, :generated))
      change(set_attribute(:state, :reserved))
      change(Axonn.Assets.Changes.DeriveKey)
    end

    create :reserve_design do
      description("""
      Records a completed design variant's document before its bytes are
      written (`assets/FR-012`). The platform produced the bytes, so the
      action sets the media type and the provenance; neither is accepted.
      """)

      accept([:tenant_id, :project_id])

      argument :variant_id, :uuid do
        allow_nil?(false)
      end

      argument :filename, :string do
        allow_nil?(false)
        constraints(min_length: 1, trim?: true)
      end

      change(set_attribute(:variant_id, arg(:variant_id)))
      change(set_attribute(:filename, arg(:filename)))
      change(set_attribute(:media_type, "text/html"))
      change(set_attribute(:origin, :generated))
      change(set_attribute(:state, :reserved))
      change(Axonn.Assets.Changes.DeriveKey)
    end

    update :store do
      description("""
      The second half of the two-phase write: the bytes landed, and this is
      what landed. Moves the row to `:stored`, at which point `:for_project`
      will return it (`assets/FR-004`).
      """)

      accept([])

      argument :byte_size, :integer do
        allow_nil?(false)
        constraints(min: 0)
      end

      argument :checksum, :string do
        allow_nil?(false)
        constraints(min_length: 1, trim?: true)
      end

      change(set_attribute(:byte_size, arg(:byte_size)))
      change(set_attribute(:checksum, arg(:checksum)))
      change(set_attribute(:state, :stored))
      change(set_attribute(:stored_at, &DateTime.utc_now/0))
    end

    update :record_poster do
      description("""
      Notes that a design document's poster is stored beside its bytes, under
      a key derived from the asset's own (`studio/FR-326`).
      """)

      require_atomic?(false)

      change(fn changeset, _context ->
        Ash.Changeset.force_change_attribute(
          changeset,
          :poster_key,
          Axonn.Assets.poster_key(changeset.data)
        )
      end)
    end

    update :publish do
      description("""
      Publishes a stored house asset into a library collection
      (`assets/FR-020`); an operator's studio account only.
      """)

      accept([])

      argument :collection, :string do
        allow_nil?(false)
        constraints(min_length: 1)
      end

      validate(attribute_equals(:state, :stored))

      change(set_attribute(:collection, arg(:collection)))
      change(set_attribute(:published_at, &DateTime.utc_now/0))
      change(set_attribute(:withdrawn_at, nil))
    end

    update :withdraw do
      description("""
      Takes a published asset out of its collection (`assets/FR-020/S3`); an
      operator's studio account only.
      """)

      accept([])

      validate(present(:published_at))
      validate(absent(:withdrawn_at))

      change(set_attribute(:withdrawn_at, &DateTime.utc_now/0))
    end

    destroy :discard do
      description("""
      Removes the record. ⚠️ The object is removed first and the record last
      (`assets/FR-006`), and that ordering lives in the domain function rather
      than here -- a destroy that also deleted bytes would make the record the
      thing that vanishes when the object store is the thing that failed.
      """)

      primary?(true)
    end
  end

  identities do
    identity(:one_per_variant, [:variant_id])
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
