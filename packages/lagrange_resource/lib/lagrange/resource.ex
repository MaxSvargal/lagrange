defmodule Lagrange.Resource do
  use Lagrange.Boundary,
    deps: [Lagrange.Config, Lagrange.Owner, Lagrange.Scope, Lagrange.Verification.Runtime]

  @tenant_isolation %Spark.Dsl.Section{
    name: :tenant_isolation,
    describe: """
    States whether this resource's rows belong to one tenant, and is checked.

    Exactly one of three declarations, and no default. `isolated?(true)` is a
    claim the verifier holds the resource to: it must carry a policy comparing
    its tenant identifier to the caller's scope. `isolated?(false)` needs a
    `reason`, because the five resources measured as correctly not isolated are
    not isolated for five different reasons and a keyword with no reason
    records that someone typed, not that someone decided.

    `isolated?(:by_check)` is isolation no declaration can grade: it lives in
    a check module, or in a comparison on the row's own id. It needs a
    `reason` too, naming where the isolation lives, and the classifier is not
    consulted for it (OPEN-012).
    """,
    examples: [
      """
      tenant_isolation do
        isolated?(true)
      end
      """,
      """
      tenant_isolation do
        isolated?(false)
        reason("the skill catalog is platform data: one row set serves every tenant")
      end
      """,
      """
      tenant_isolation do
        isolated?(:by_check)
        reason("the row is the tenant: reads compare id with ^context(:tenant_id)")
      end
      """
    ],
    schema: [
      isolated?: [
        # ⚠️ Not `:boolean`: absence is a state the verifier must report, and
        # `Spark.InfoGenerator` rejects `default: nil` on a boolean.
        type: {:in, [true, false, :by_check, nil]},
        default: nil,
        doc: """
        Whether the resource's rows belong to one tenant: `true`, `false`, or
        `:by_check` when the isolation lives where no declaration can grade it.
        No default: absence is a distinct state, and the verifier reports it
        rather than guessing.
        """
      ],
      reason: [
        type: :string,
        doc: """
        Why this resource is not tenant-isolated or, for `:by_check`, where its
        isolation lives. Required when `isolated?` is `false` or `:by_check`,
        and may not be blank.
        """
      ]
    ]
  }

  @tenant_content %Spark.Dsl.Section{
    name: :tenant_content,
    describe: """
    States that this resource's rows are an organization's content: the column
    that holds the organization, and either that the offboarding removal
    deletes the rows, why they are kept, or that the product offboards them.
    Declaring it commits the resource to the platform's export and removal
    unless it says `offboarding :product`. A resource with no section is not
    tenant content.
    """,
    examples: [
      """
      tenant_content do
        key :tenant_id
      end
      """,
      """
      tenant_content do
        key :tenant_id
        from :run
        removed_with :run
      end
      """,
      """
      tenant_content do
        key :tenant_id
        kept "metering/FR-029: de-identified by finalize, kept for invoices and audits"
      end
      """,
      """
      tenant_content do
        key :tenant_id
        export false
        export_reason "a cache rebuilt from the exported rows"
      end
      """,
      """
      tenant_content do
        key :tenant_id
        offboarding :product
        offboarding_reason "the product's lifecycle participant removes and exports these rows"
      end
      """
    ],
    schema: [
      key: [
        type: :atom,
        required: true,
        doc: "The attribute of this resource that holds the organization."
      ],
      from: [
        type: :atom,
        doc: """
        A `belongs_to` whose row supplies the key when this row is created. The
        key is copied from that parent and never taken from input.
        """
      ],
      removed_with: [
        type: :atom,
        doc: """
        A `belongs_to` whose destination is removed: the removal deletes this
        resource's rows by the parent ids of each of the parent's batches, so
        the resource is not a step of its own.
        """
      ],
      kept: [
        type: :string,
        doc: "Why the removal keeps these rows. A kept resource is never a removal step."
      ],
      unowned_rows: [
        type: :string,
        doc: """
        Why some rows hold no organization (the key stays nullable): platform
        rows the removal never reaches.
        """
      ],
      export: [
        type: :boolean,
        default: true,
        doc: """
        Whether the organization's export carries these rows (`tenancy/FR-033`).
        `false` needs `export_reason`, which the export's manifest records.
        """
      ],
      export_reason: [
        type: :string,
        doc: "Why the export leaves these rows out."
      ],
      offboarding: [
        type: {:one_of, [:platform, :product]},
        default: :platform,
        doc: """
        Who offboards these rows (`tenancy/FR-035`). `:product` leaves them out of
        the platform's export and removal; the product's own lifecycle
        participant removes them. It needs `offboarding_reason` and sits beside
        none of `kept`, `removed_with`, `export` or `export_reason`.
        """
      ],
      offboarding_reason: [
        type: :string,
        doc: "Why the product, not the platform, offboards these rows."
      ]
    ]
  }

  @row_level_security %Spark.Dsl.Section{
    name: :row_level_security,
    describe: """
    Opts this resource out of the derived row-level security policy
    (`platform/FR-248`). Without the section, a resource on attribute
    multitenancy or with a `tenant_content` key carries the policy and the
    change and preparation that set `lagrange.tenant`. `derive?(false)` drops
    all three and needs a `reason`: the table still holds one tenant's rows,
    so this is not `isolated?(false)`. A product that keeps its own barrier on
    every table sets `config :lagrange_resource, tenant_policy_from_multitenancy: false`
    instead.
    """,
    examples: [
      """
      row_level_security do
        derive?(false)
        reason("the product keeps its own tenant_isolation policy on tenant_id")
      end
      """
    ],
    schema: [
      derive?: [
        type: :boolean,
        default: true,
        doc: "Whether the platform derives its tenant policy for this resource."
      ],
      reason: [
        type: :string,
        doc: """
        Why the resource carries no platform policy, naming the barrier that
        keeps its tenants apart. Required, and not blank, with `derive?(false)`.
        """
      ]
    ]
  }

  @moduledoc """
  A `Spark.Dsl.Extension`: a resource says, once, whether it is
  tenant-isolated, and `Lagrange.Resource.Verifiers.TenantIsolation` checks the
  claim at compile time. Without it, a resource that forgot to filter on its
  tenant looks like one that decided not to. It declares and checks.
  `Lagrange.Resource` itself injects nothing; isolation is adopted by naming
  `Lagrange.Resource.TenantOwned`.

      use Ash.Resource,
        domain: MyApp.Catalog,
        extensions: [Lagrange.Resource]

      tenant_isolation do
        isolated?(true)
      end

  This module names nothing outside its package (`platform/FR-004`).

  `Lagrange.Resource.Info` has the generated accessors:

      Lagrange.Resource.Info.tenant_isolation_isolated?(MyApp.Catalog.Order)
      #=> true

      Lagrange.Resource.Info.tenant_isolation_reason(MyApp.Catalog.Country)
      #=> {:ok, "the country list is shared reference data: ..."}

  `nil` from the first means no declaration. `:by_check` is not a boolean, so
  compare with `== true` rather than negating the answer.

  `Lagrange.Resource.TenantIsolation.classify/1` reads the policies themselves;
  the verifier grades the claim against it.
  """
  @moduledoc tier: :extension

  use Spark.Dsl.Extension,
    sections: [
      @tenant_isolation,
      @tenant_content,
      @row_level_security,
      Lagrange.Resource.Objectives.section(),
      Lagrange.Resource.RecordReference.section()
    ],
    transformers: [
      Lagrange.Resource.Transformers.TenantFromParent,
      Lagrange.Resource.Transformers.RowLevelSecurity,
      Lagrange.Resource.Transformers.ReadOnlyScope,
      Lagrange.Resource.Transformers.Observability,
      Lagrange.Resource.Transformers.RecordReference
    ],
    verifiers: [
      Lagrange.Resource.Verifiers.Observability,
      Lagrange.Resource.Verifiers.TenantIsolation,
      Lagrange.Resource.Verifiers.TenantContent,
      Lagrange.Resource.Verifiers.TenantKey,
      Lagrange.Resource.Verifiers.RowLevelSecurity,
      Lagrange.Resource.Verifiers.StateGuard,
      Lagrange.Resource.Verifiers.TimeOrderedKey
    ]

  @doc "The repo `config :lagrange_kernel, :repo` names (`engine/FR-442`)."
  @spec repo() :: module()
  def repo, do: Lagrange.Config.fetch_env!(:lagrange_kernel, :repo)

  @doc """
  The repo the named system paths (purge, export) read and write across
  tenants through (`platform/FR-078`): `config :lagrange_resource, :system_repo`,
  connecting as a role that bypasses row-level security, or `repo/0`.
  """
  @spec system_repo() :: module()
  def system_repo, do: Lagrange.Config.get_env(:lagrange_resource, :system_repo) || repo()

  @doc "Whether `actor` is the `operator` struct of `config :lagrange_resource, :operator_access`."
  @spec operator?(term()) :: boolean()
  def operator?(actor), do: is_struct(actor, operator_access(:operator))

  @doc "One module of `config :lagrange_resource, :operator_access`, read at call time."
  @spec operator_access(atom()) :: module()
  def operator_access(key),
    do: :lagrange_resource |> Lagrange.Config.seam!(:operator_access) |> Keyword.fetch!(key)
end
