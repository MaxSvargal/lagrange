defmodule Lagrange.Resource.Invariants do
  @moduledoc """
  The `invariants` section (`platform/FR-127`): a business rule the rows of
  a resource keep.

      invariants do
        invariant :never_overdrawn,
          holds: expr(credits_left >= 0),
          after: [:draw],
          enforce: :refuse,
          explain: "This grant has no credits left."
      end

  `after` is a word Elixir reserves inside a `do` block, so an invariant is
  written with keywords. The section also declares action laws
  (`testing/FR-1265`): `idempotent :post`, and `inverse :reverse, of: :post,
  measure: expr(balance)`.
  """
  @moduledoc tier: :extension

  alias Lagrange.Resource.Invariants.Invariant

  @invariant %Spark.Dsl.Entity{
    name: :invariant,
    target: Invariant,
    args: [:name],
    identifier: :name,
    no_depend_modules: [:on, :keys, :enforce, :scan],
    describe: "A condition every row of `on` holds, and the actions that can break it.",
    examples: [
      """
      invariant :never_overdrawn,
        holds: expr(credits_left >= 0),
        after: [:draw],
        enforce: :refuse,
        explain: "This grant has no credits left."
      """
    ],
    schema: [
      name: [type: :atom, required: true, doc: "The invariant's name."],
      on: [type: :atom, doc: "The resource whose rows it is about. Defaults to this one."],
      holds: [type: :any, required: true, doc: "The condition, an Ash expression over `on`."],
      after: [
        type: {:wrap_list, :atom},
        required: true,
        doc: "The create, update and destroy actions of this resource that can break it."
      ],
      keys: [
        type: {:tuple, [:atom, :atom]},
        doc: """
        A `{Module, :fun}` called as `fun(result, changeset)`, answering the primary
        keys of the `on` rows the action touched. Without it the action's own record
        is the row. A map per key where the primary key has several fields.
        """
      ],
      enforce: [
        type: {:or, [{:in, [:refuse, :report, :off]}, {:tuple, [:atom, :atom]}]},
        required: true,
        doc: """
        `:refuse`, `:report` or `:off`, or a `{Module, :fun}` called as
        `fun(tenant, invariant)` on each check and answering one of them.
        """
      ],
      explain: [type: :string, required: true, doc: "What a person reads when it is refused."],
      scan: [
        type: :atom,
        doc: """
        A module answering `violations(invariant, tenant, keys)` for a condition over
        a history; `keys` is a list of keys, or `:all`.
        """
      ]
    ]
  }

  @idempotent %Spark.Dsl.Entity{
    name: :idempotent,
    target: Lagrange.Resource.Invariants.Law,
    args: [:action],
    auto_set_fields: [kind: :idempotent],
    describe: "Running the action twice on a row leaves the row running it once leaves.",
    examples: ["idempotent :post"],
    no_depend_modules: [:on],
    schema: [
      action: [type: :atom, required: true, doc: "The update action."],
      on: [
        type: {:wrap_list, :atom},
        default: [],
        doc:
          "Domains or resources whose rows the action writes: the law compares them and fails when no draw moved one (`verification/FR-10454`)."
      ]
    ]
  }

  @inverse %Spark.Dsl.Entity{
    name: :inverse,
    target: Lagrange.Resource.Invariants.Law,
    args: [:action],
    auto_set_fields: [kind: :inverse],
    no_depend_modules: [:on],
    describe: "Running `of` and then this action returns `measure` to its value before `of`.",
    examples: ["inverse :reverse, of: :post, measure: expr(balance)"],
    schema: [
      action: [type: :atom, required: true, doc: "The action that undoes `of`."],
      of: [type: :atom, required: true, doc: "The action it undoes."],
      measure: [
        type: :any,
        required: true,
        doc:
          "An Ash expression over the row; the calculations and aggregates it names are loaded."
      ],
      on: [
        type: {:wrap_list, :atom},
        default: [],
        doc:
          "Domains or resources whose rows the action writes: the law compares them and fails when no draw moved one (`verification/FR-10454`)."
      ]
    ]
  }

  @invariants %Spark.Dsl.Section{
    name: :invariants,
    describe: "The business rules this resource's actions keep, and its action laws.",
    imports: [Ash.Expr],
    examples: [
      """
      invariants do
        invariant :never_overdrawn,
          holds: expr(credits_left >= 0),
          after: [:draw],
          enforce: :refuse,
          explain: "This grant has no credits left."

        idempotent :post
      end
      """
    ],
    entities: [@invariant, @idempotent, @inverse]
  }

  use Spark.Dsl.Extension,
    sections: [@invariants],
    transformers: [Lagrange.Resource.Invariants.Transformers.AddChecks],
    verifiers: [Lagrange.Resource.Invariants.Verifiers.Declarations]
end
