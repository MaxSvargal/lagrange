defmodule Lagrange.Resource.Verification do
  @moduledoc """
  The `verification` section: an action's declared `outcomes`, its
  `ensures` checks, why an action has no examples, the named states its
  examples build, and the states each action may start from
  (`verification/FR-002`, `verification/FR-004`, `verification/FR-009`,
  `verification/FR-012`, `verification/FR-014`).
  """
  @moduledoc tier: :extension

  use Lagrange.Boundary, top_level?: true, deps: [Lagrange.Verification.Runtime]

  defmodule Outcomes do
    @moduledoc "An action's declared paths."
    @moduledoc tier: :internal
    defstruct [:action, :outcomes, __spark_metadata__: nil]
  end

  defmodule Ensures do
    @moduledoc "A `{Module, :fun}` called as `fun(result, changeset_query_or_input)`."
    @moduledoc tier: :internal
    defstruct [:action, :check, __spark_metadata__: nil]
  end

  defmodule Untested do
    @moduledoc "Why an action has no examples."
    @moduledoc tier: :internal
    defstruct [:action, :reason, __spark_metadata__: nil]
  end

  defmodule State do
    @moduledoc "A named set of attribute values an example's `given` builds."
    @moduledoc tier: :internal
    defstruct [:name, :attributes, __spark_metadata__: nil]
  end

  defmodule Transition do
    @moduledoc "The values of `attribute` an action may start from."
    @moduledoc tier: :internal
    defstruct [:action, :from, :attribute, __spark_metadata__: nil]
  end

  @outcomes %Spark.Dsl.Entity{
    name: :outcomes,
    target: Outcomes,
    args: [:action, :outcomes],
    describe: "The paths `action` can take, each covered by an example.",
    examples: ["outcomes :withdraw, [:ok, {:invalid, :amount}]"],
    schema: [
      action: [type: :atom, required: true, doc: "The action."],
      outcomes: [
        type: {:list, :any},
        required: true,
        doc: "`:ok`, `{:invalid, field}` and the like."
      ]
    ]
  }

  @ensures %Spark.Dsl.Entity{
    name: :ensures,
    target: Ensures,
    args: [:action, :check],
    describe: """
    A check that holds after `action` succeeds: `fun(result, changeset)` on
    create, update and destroy, `fun(result, query_or_input)` on read and
    generic actions. It returns a boolean and never stops the action outside
    test.
    """,
    examples: ["ensures :withdraw, {Ledger.Checks, :balance_dropped?}"],
    schema: [
      action: [type: :atom, required: true, doc: "The action."],
      check: [type: :any, required: true, doc: "A `{Module, :fun}` reference."]
    ]
  }

  @untested %Spark.Dsl.Entity{
    name: :untested,
    target: Untested,
    args: [:action, :reason],
    describe: "Why `action` has no examples; counted against `untested.ceiling`.",
    examples: [~s(untested :refund, "exercised only through the billing provider's sandbox")],
    schema: [
      action: [type: :atom, required: true, doc: "The action."],
      reason: [type: :string, required: true, doc: "Why it has no examples."]
    ]
  }

  @state %Spark.Dsl.Entity{
    name: :state,
    target: State,
    args: [:name, :attributes],
    describe: """
    A row state examples build by name. `:unique` gives an attribute a value
    unique to each example.
    """,
    examples: ["state :pending_custom, kind: :custom, status: :pending"],
    schema: [
      name: [type: :atom, required: true, doc: "The state's name."],
      attributes: [type: :keyword_list, required: true, doc: "Attribute values."]
    ]
  }

  @transition %Spark.Dsl.Entity{
    name: :transition,
    target: Transition,
    args: [:action],
    describe: "The values of `attribute` `action` may start from; every other value is refused.",
    examples: ["transition :expire_unverified, from: [:pending]"],
    schema: [
      action: [type: :atom, required: true, doc: "The action."],
      from: [type: {:list, :atom}, required: true, doc: "The allowed starting values."],
      attribute: [type: :atom, default: :status, doc: "The state attribute."]
    ]
  }

  @verification %Spark.Dsl.Section{
    name: :verification,
    describe:
      "Declared outcomes, postconditions, untested reasons, named states and transitions.",
    entities: [@outcomes, @ensures, @untested, @state, @transition]
  }

  use Spark.Dsl.Extension,
    sections: [@verification],
    transformers: [Lagrange.Resource.Verification.Transformers.AddEnsures],
    verifiers: [Lagrange.Resource.Verification.Verifiers.Declarations]
end
