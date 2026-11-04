defmodule Lagrange.Hosting.ApplicationSecret do
  @moduledoc """
  One named value a project's application reads at runtime.

  ## ⚠️ Write-only is the ABSENCE of a read path, not a policy

  `secret` is `public?: false`, `sensitive? true` and `select_by_default?
  false`, and there is no `update` action. The plaintext leaves the table
  through exactly one action, `for_install`, and that action refuses every
  caller holding an actor: its callers are `Lagrange.Hosting.ApplicationEnv` and
  `Lagrange.Hosting.PaymentWebhook`, running `authorize?: false` on the
  platform's side of the line.
  `Lagrange.Hosting.Artifact` makes the same argument about the update action it
  does not have -- a policy can be satisfied by the right actor, widened by the
  next change, or bypassed by the `authorize?: false` every platform caller in
  this domain already passes. `for_project` and `for_install` are two actions
  rather than one with an option for that reason.

  ⚠️ `select_by_default? false` is what protects a read: `public?` governs API
  exposure, not what `Ash.read/2` selects, so without it `for_project` would
  return the value beside the name.

  ## ⚠️ Both protections on `secret`

  `AshSandbox.EncryptedSecret` guards a reader of the table; `sensitive?`
  guards a reader of a log. `Lagrange.ModelAccess.Credential` states why neither
  implies the other, and records the limit of the pair: a changeset in flight
  still prints the value.

  ## The owner comes from the project, never from the caller

  `put` takes no `owner_ref`. `Lagrange.Hosting.ApplicationSecret.Changes.OwnFromProject`
  copies it off the project named by `project_ref`, so the policy's
  `Lagrange.Hosting.OwnerCheck` compares the *project's* owner with the actor's.
  An accepted `owner_ref` would let a member of one organization store a row
  under their own owner against another organization's project -- and, through
  the upsert, replace that project's value.

  ## Placement

  Same as every sibling in `Lagrange.Hosting`: the platform database, an opaque
  `owner_ref` and `project_ref` rather than foreign keys, and the owner check as
  the whole boundary. This is the domain's most sensitive value inheriting its
  weaker guarantee, which is why its tests assert the refusal
  directly.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.Effects]

  alias Lagrange.Hosting.ApplicationSecret.Changes
  alias Lagrange.Hosting.ApplicationSecret.Effects

  # The prefix of every value the platform issues into a workspace itself
  # (`Lagrange.Hosting.Credentials.env/1`).
  @platform_prefixes ["LAGRANGE_", "AXONN_"]

  postgres do
    table("hosting_application_secrets")

    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_application_secrets_owner_ref_id_index",
        concurrently: true
      )
    end
  end

  policies do
    policy always() do
      authorize_if(Lagrange.Hosting.OwnerCheck)
    end

    # ⚠️ The plaintext's one reader runs `authorize?: false`, which skips this
    # block entirely. Anything arriving here with an actor is a surface, and a
    # surface never reads a value back.
    policy action(:for_install) do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:owner_ref)
  end

  effects do
    effect(:refresh_workspaces,
      on: [:put, :declare, :remove],
      run: Effects.RefreshWorkspaces,
      key: &Effects.write_key/1,
      payload: &Effects.project/1
    )

    effect(:register_payment_webhook,
      on: [:put, :declare, :remove],
      run: Effects.RegisterPaymentWebhook,
      key: &Effects.write_key/1,
      payload: &Effects.project/1,
      when: &Effects.payment_secret?/1
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :owner_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :project_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    # The shape `sh` can export. The platform prefix refusal is a separate validation
    # below so that the two mistakes get two sentences.
    attribute :name, :string do
      allow_nil?(false)
      public?(true)

      constraints(
        match: ~r/^[A-Z_][A-Z0-9_]*$/,
        trim?: false
      )
    end

    # Nil on a row a build declared and nobody has set yet.
    attribute :secret, AshSandbox.EncryptedSecret do
      allow_nil?(true)
      public?(false)
      sensitive?(true)
      select_by_default?(false)
    end

    # When the value was last replaced. Not an `update_timestamp`: a rotation
    # is the only thing that changes this row, and the name should say so.
    attribute :set_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    attribute :set_by, :string do
      description("Who set the value last: `person:<id>` or `platform`.")
      allow_nil?(true)
      public?(true)
    end

    # Written by a build for a secret its catalog items declare.
    attribute :declared_by_build, :boolean do
      allow_nil?(false)
      default(false)
      public?(true)
    end

    # What the application's items need it for, as their declaration says.
    attribute :needed_for, :string do
      public?(true)
      constraints(trim?: false)
    end

    # The name of the platform default that stands in until the project sets
    # its own value. Never a value.
    attribute :default, :string do
      public?(true)
    end
  end

  actions do
    read :read do
      description("Every secret the actor owns, by name and when it was set -- never the value.")
      primary?(true)
    end

    read :for_project do
      description("""
      One project's secrets, by name and when each was set, sorted by name.
      Never the value: `secret` is not selected, and no read with an actor can
      select it.
      """)

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_ref == ^arg(:project_ref)))
      prepare(build(sort: [name: :asc]))
    end

    create :put do
      description("""
      Stores a value under a name for one project, replacing the value already
      stored under that name. Rotating a secret and setting one are the same
      act. The project's workspaces are rewritten afterwards, and a rewrite
      that fails does not fail the write (`sandbox/FR-108/S3`).
      """)

      accept([:set_by])
      upsert?(true)
      upsert_identity(:unique_secret)
      upsert_fields([:secret, :set_at, :set_by])

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      argument :name, :string do
        allow_nil?(false)
        constraints(trim?: false)
      end

      argument :secret, :string do
        allow_nil?(false)
        sensitive?(true)
        constraints(trim?: false)
      end

      change(set_attribute(:project_ref, arg(:project_ref)))
      change(set_attribute(:name, arg(:name)))
      change(set_attribute(:secret, arg(:secret)))
      change(set_attribute(:set_at, &DateTime.utc_now/0))
      change(Changes.OwnFromProject)
    end

    create :declare do
      description("""
      Records a secret the project's catalog items declare, before it has a
      value: its name, what it is needed for and the platform default that
      may stand in. Declaring again updates the description and never
      clears a value a person set (`sandbox/FR-232`).
      """)

      accept([:needed_for, :default])
      upsert?(true)
      upsert_identity(:unique_secret)
      upsert_fields([:declared_by_build, :needed_for, :default])

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      argument :name, :string do
        allow_nil?(false)
        constraints(trim?: false)
      end

      change(set_attribute(:project_ref, arg(:project_ref)))
      change(set_attribute(:name, arg(:name)))
      change(set_attribute(:declared_by_build, true))
      change(Changes.OwnFromProject)
    end

    destroy :remove do
      description("""
      Removes a secret. The application stops receiving it at its next start;
      the project's workspaces are rewritten afterwards.
      """)

      require_atomic?(false)
    end

    read :for_install do
      description("""
      One project's secrets WITH their values, for the installer only. Refuses
      every caller holding an actor; the installer runs `authorize?: false`.
      """)

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_ref == ^arg(:project_ref)))

      prepare(
        build(select: [:id, :owner_ref, :project_ref, :name, :secret, :set_at, :set_by, :default])
      )

      prepare(build(sort: [name: :asc]))
    end
  end

  identities do
    identity(:unique_secret, [:project_ref, :name])
  end

  validations do
    validate(
      fn changeset, _context ->
        case Lagrange.Hosting.ApplicationSecret.platform_prefix(
               Ash.Changeset.get_attribute(changeset, :name)
             ) do
          nil ->
            :ok

          prefix ->
            {:error,
             field: :name,
             message: "names beginning with #{prefix} are the platform's own; choose another name"}
        end
      end,
      on: [:create]
    )

    validate(Lagrange.Hosting.ApplicationSecret.Validations.NotASetting, on: [:create])
  end

  @doc "The platform's prefix `name` begins with, which a stored name may not, or `nil`."
  @spec platform_prefix(term()) :: String.t() | nil
  def platform_prefix(name) when is_binary(name),
    do: Enum.find(@platform_prefixes, &String.starts_with?(name, &1))

  def platform_prefix(_name), do: nil
end
