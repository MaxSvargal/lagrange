defmodule Lagrange.Resource.Verification do
  @moduledoc """
  The `verification` section: an action's declared `outcomes`, its
  `requires` and `ensures` checks, why an action has no examples, the named states its
  examples build, the states each action may start from, its printed
  forms' golden files and its laws of order and conservation (`verification/FR-002`, `verification/FR-004`, `verification/FR-009`,
  `verification/FR-012`, `verification/FR-014`, `verification/FR-1244`,
  `verification/FR-1245`, `verification/FR-1247`).
  """
  @moduledoc tier: :extension

  use Lagrange.Boundary, top_level?: true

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

  defmodule Requires do
    @moduledoc "A `{Module, :fun}` called before the action as `fun(input, record_before)`."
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

  defmodule Commutes do
    @moduledoc "Actions whose independent documents may run in any order."
    @moduledoc tier: :extension
    defstruct [:actions, on: [], __spark_metadata__: nil]

    @type t :: %__MODULE__{}
  end

  defmodule Conserves do
    @moduledoc "A sum over the tenant's rows the actions leave unchanged."
    @moduledoc tier: :extension
    defstruct [:measure, :over, on: [], __spark_metadata__: nil]

    @type t :: %__MODULE__{}
  end

  defmodule Golden do
    @moduledoc "A printed form checked against its golden file."
    @moduledoc tier: :internal
    defstruct [:name, :render, :state, volatile: [], __spark_metadata__: nil]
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

  @requires %Spark.Dsl.Entity{
    name: :requires,
    target: Requires,
    args: [:action, :check],
    describe: """
    A check that holds before `action` runs: `fun(input, record)`, where
    `record` is the record before the write on update and destroy and `nil`
    otherwise. It runs before the action's changes; in dev and test a
    violation raises naming the caller.
    """,
    examples: ["requires :post, {Ledger.Checks, :period_open?}"],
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

  @golden %Spark.Dsl.Entity{
    name: :golden,
    target: Golden,
    args: [:name],
    describe: """
    A printed form of this resource, rendered from a named state and compared
    with the committed `test/golden/<Resource>.<name>.form`. `render` is
    called with the record and returns the text, or `{text, %{field => printed}}`
    naming the value each volatile field printed.
    """,
    examples: [
      "golden :invoice, render: {Sales.Forms, :invoice}, state: :issued, volatile: [:printed_at]"
    ],
    schema: [
      name: [type: :atom, required: true, doc: "The form's name."],
      render: [type: :any, required: true, doc: "A `{Module, :fun}` called with the record."],
      state: [type: :atom, required: true, doc: "The declared state it is rendered from."],
      volatile: [
        type: {:list, :atom},
        default: [],
        doc: "The fields whose printed value is blanked."
      ]
    ]
  }

  @commutes %Spark.Dsl.Entity{
    name: :commutes,
    target: Commutes,
    args: [:actions],
    describe: """
    Independent documents of these actions, run in either order from one
    state, leave the same state. The state is the rows of the tenant-scoped
    resources of the domain, of the resources its relationships reach and of
    `on`.
    """,
    examples: ["commutes [:post, :void]"],
    no_depend_modules: [:on],
    schema: [
      actions: [type: {:wrap_list, :atom}, required: true, doc: "The actions."],
      on: [
        type: {:wrap_list, :atom},
        default: [],
        doc:
          "Domains or resources whose rows the action writes: the law compares them and fails when no draw moved one (`verification/FR-10454`)."
      ]
    ]
  }

  @conserves %Spark.Dsl.Entity{
    name: :conserves,
    target: Conserves,
    args: [:measure],
    describe: "The sum of `measure` over the tenant's rows is unchanged by the actions `over`.",
    examples: ["conserves :quantity, over: [:transfer]"],
    no_depend_modules: [:on],
    schema: [
      measure: [
        type: :atom,
        required: true,
        doc: "A numeric attribute, calculation or aggregate."
      ],
      over: [type: {:wrap_list, :atom}, required: true, doc: "The actions that keep the sum."],
      on: [
        type: {:wrap_list, :atom},
        default: [],
        doc:
          "Domains or resources whose rows the action writes: the law compares them and fails when no draw moved one (`verification/FR-10454`)."
      ]
    ]
  }

  @verification %Spark.Dsl.Section{
    name: :verification,
    describe:
      "Declared outcomes, preconditions, postconditions, untested reasons, named states, transitions, golden forms and laws of order and conservation.",
    examples: [
      """
      verification do
        outcomes :withdraw, [:ok, {:invalid, :amount}]
        requires :withdraw, {Ledger.Checks, :period_open?}
        ensures :withdraw, {Ledger.Checks, :balance_dropped?}
        untested :refund, "exercised only through the billing provider's sandbox"
      end
      """
    ],
    entities: [
      @outcomes,
      @ensures,
      @requires,
      @untested,
      @state,
      @transition,
      @golden,
      @commutes,
      @conserves
    ]
  }

  use Spark.Dsl.Extension,
    sections: [@verification],
    transformers: [Lagrange.Resource.Verification.Transformers.AddEnsures],
    verifiers: [Lagrange.Resource.Verification.Verifiers.Declarations]
end
