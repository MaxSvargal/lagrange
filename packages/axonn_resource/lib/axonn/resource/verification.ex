defmodule Axonn.Resource.Verification do
  @moduledoc """
  The `verification` section: an action's declared `outcomes`, its
  `ensures` checks, and why an action has no examples (`verification/FR-002`,
  `verification/FR-004`, `verification/FR-009`).
  """

  defmodule Outcomes do
    @moduledoc "An action's declared paths."
    defstruct [:action, :outcomes, __spark_metadata__: nil]
  end

  defmodule Ensures do
    @moduledoc "A `{Module, :fun}` called as `fun(result, changeset_query_or_input)`."
    defstruct [:action, :check, __spark_metadata__: nil]
  end

  defmodule Untested do
    @moduledoc "Why an action has no examples."
    defstruct [:action, :reason, __spark_metadata__: nil]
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

  @verification %Spark.Dsl.Section{
    name: :verification,
    describe: "Declared outcomes, postconditions and untested reasons, keyed by action.",
    entities: [@outcomes, @ensures, @untested]
  }

  use Spark.Dsl.Extension,
    sections: [@verification],
    transformers: [Axonn.Resource.Verification.Transformers.AddEnsures],
    verifiers: [Axonn.Resource.Verification.Verifiers.Declarations]
end
