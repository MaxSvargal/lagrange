defmodule Lagrange.Hosting.Environment do
  @moduledoc """
  the product's binding of `AshSandbox.EnvironmentTemplate`.

  `target_stack` here selects the mechanism through
  `Lagrange.Hosting.Registry`, keyed off the `:sandbox_mechanisms` configuration.

  `registry_resource` names the product's binding of the sandbox registry, which the
  template reads to decide whether this environment has a live sandbox before
  letting `network_allowlist` change. It is the product's module named at
  the product's call site: `ash_sandbox` compiles knowing nothing about it.

  ## ⚠️ `availability_mode` is derived here, and therefore not caller input

  Naming `availability_derivation:` is what takes the choice away: it removes
  `:availability_mode` from the accept lists of `:create` and `:update`, runs
  `Lagrange.Hosting.Changes.DeriveAvailability` on both, and adds
  `:rederive_availability`.

  ⚠️ A caller that passes `availability_mode:` is **refused** with
  `Ash.Error.Invalid.NoSuchInput`, not silently ignored, so it learns why.

  The library's own ETS fixtures, which name no derivation, still accept the
  field.

  `:idle_timeout_seconds` stays accepted. *How long* an on-demand environment
  waits is still the operator's choice; *whether it is on-demand at all* is not.
  """
  @moduledoc tier: :public
  use AshSandbox.EnvironmentTemplate,
    extensions: [Lagrange.Resource],
    data_layer: AshPostgres.DataLayer,
    domain: Lagrange.Hosting,
    repo: Application.compile_env!(:lagrange_kernel, :repo),
    table: "hosting_environments",
    project_resource: Lagrange.Hosting.Project,
    registry_resource: Lagrange.Hosting.SandboxRecord,
    availability_derivation: Lagrange.Hosting.Changes.DeriveAvailability

  tenant_isolation do
    isolated?(:by_check)
    reason("the template's owner check compares owner_ref with the actor's")
  end

  tenant_content do
    key(:owner_ref)
  end

  postgres do
    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_environments_owner_ref_id_index",
        concurrently: true
      )
    end
  end

  # ⚠️ Host sections merge onto the template's: repeated Spark sections ADD to
  # what `AshSandbox.EnvironmentTemplate` declared, which keeps the pin out of
  # `ash_sandbox`, a library that knows nothing about artifacts.
  attributes do
    # The pin. One artifact, current, per environment.
    #
    # ⚠️ A stored column, not an aggregate over deployments: deriving it would
    # make a rollback write a fake deployment row to move the pin, and put an
    # aggregate over a growing table on the crash-restart boot path.
    #
    # Nullable, because an environment that has never been published to has no
    # pin. That is the fact the publish control renders as "never published"
    # rather than as "0 changes", and the three answers are not two.
    attribute :current_artifact_ref, :uuid do
      public?(true)
    end

    attribute :missing_extensions, {:array, :string} do
      description(
        "The extensions the server could not create in this environment's database (`sandbox/FR-247`)."
      )

      allow_nil?(false)
      default([])
      public?(true)
    end

    attribute :proven_commit_sha, :string do
      description("The last commit a proof passed on in this environment (`sandbox/FR-248`).")
      public?(true)
    end

    attribute :proven_tree_sha, :string do
      description("The tree of `proven_commit_sha`, which a publish compares.")
      public?(true)
    end

    attribute :proven_at, :utc_datetime_usec do
      public?(true)
    end
  end

  # ⚠️ A separate action, not `:update`: the template's `accept` lists are
  # literals inside `ash_sandbox`, so `:update` cannot accept an attribute the
  # host added.
  actions do
    update :pin_artifact do
      description("""
      Moves the environment's pin to `artifact_ref`, or clears it.

      Nullable on purpose: a failed first publish has no previous artifact to
      re-pin, and the rollback path has to be able to put the environment back
      to having no pin rather than leaving it pointing at the artifact that
      just failed.
      """)

      argument :artifact_ref, :uuid do
        allow_nil?(true)
      end

      accept([])
      change(set_attribute(:current_artifact_ref, arg(:artifact_ref)))
    end

    update :record_missing_extensions do
      description(
        "Records the extensions the server could not create in this environment's database."
      )

      argument :missing_extensions, {:array, :string} do
        allow_nil?(false)
      end

      accept([])
      change(set_attribute(:missing_extensions, arg(:missing_extensions)))
    end

    update :record_proof do
      description("Records the commit and tree a proof passed on (`sandbox/FR-248`).")

      argument :commit_sha, :string do
        allow_nil?(false)
      end

      argument :tree_sha, :string do
        allow_nil?(false)
      end

      accept([])
      change(set_attribute(:proven_commit_sha, arg(:commit_sha)))
      change(set_attribute(:proven_tree_sha, arg(:tree_sha)))
      change(set_attribute(:proven_at, &DateTime.utc_now/0))
    end
  end
end
