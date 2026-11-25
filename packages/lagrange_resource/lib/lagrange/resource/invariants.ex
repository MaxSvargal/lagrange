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
  written with keywords.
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

  @invariants %Spark.Dsl.Section{
    name: :invariants,
    describe: "The business rules this resource's actions keep.",
    imports: [Ash.Expr],
    entities: [@invariant]
  }

  use Spark.Dsl.Extension,
    sections: [@invariants],
    transformers: [Lagrange.Resource.Invariants.Transformers.AddChecks],
    verifiers: [Lagrange.Resource.Invariants.Verifiers.Declarations]
end
