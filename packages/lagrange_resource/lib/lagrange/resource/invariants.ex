defmodule Lagrange.Resource.Invariants do
  @moduledoc """
  The `invariants` section: a rule over rows that must keep holding after the
  actions that could break it (`platform/FR-127`).
  """
  @moduledoc tier: :extension

  defmodule Invariant do
    @moduledoc "A declared business rule over the rows of `on`."
    @moduledoc tier: :internal
    defstruct [
      :name,
      :on,
      :holds,
      :after,
      :keys,
      :enforce,
      :explain,
      :scan,
      :__identifier__,
      __spark_metadata__: nil
    ]
  end

  @invariant %Spark.Dsl.Entity{
    name: :invariant,
    target: Invariant,
    args: [:name, :after],
    identifier: :name,
    imports: [Ash.Expr],
    describe: """
    A condition every row of `on` holds after each action in `after`
    succeeds. `after` is the second argument: Elixir reserves the word
    inside a `do` block. `keys` finds the rows an action touched; without it
    the action's own record is the row.
    """,
    examples: [
      """
      invariant :never_overdrawn, [:draw] do
        holds expr(credits_left >= 0)
        enforce :refuse
        explain "A grant cannot be drawn below zero."
      end
      """
    ],
    schema: [
      name: [type: :atom, required: true, doc: "The invariant's name."],
      on: [type: :atom, doc: "The resource whose rows it is about; this resource by default."],
      holds: [type: :any, required: true, doc: "An Ash expression each row of `on` holds."],
      after: [
        type: {:list, :atom},
        required: true,
        doc: "The actions of this resource that can break it."
      ],
      keys: [
        type: {:tuple, [:atom, :atom]},
        doc:
          "A `{Module, :fun}` from the action's result and changeset to the touched keys of `on`."
      ],
      enforce: [
        type: {:or, [{:in, [:refuse, :report, :off]}, {:tuple, [:atom, :atom]}]},
        default: :refuse,
        doc:
          "`:refuse`, `:report`, `:off`, or a `{Module, :fun}` called with the tenant and the invariant."
      ],
      explain: [type: :string, required: true, doc: "The text a person reads."],
      scan: [
        type: :atom,
        doc: "A module answering `violations(invariant, tenant, keys)` for positions over time."
      ]
    ]
  }

  @invariants %Spark.Dsl.Section{
    name: :invariants,
    describe: "Rules over rows, checked in the transaction of the actions that could break them.",
    entities: [@invariant]
  }

  use Spark.Dsl.Extension,
    sections: [@invariants],
    verifiers: [Lagrange.Resource.Invariants.Verifiers.Declarations]
end
