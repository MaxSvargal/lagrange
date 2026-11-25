defmodule Lagrange.Engine.Flow.Dsl.Extension do
  @moduledoc """
  The `flow` section (`agents/FR-461`): `step`, `map`, `wait`, `branch` and
  `flow` (a child run). A step's name is its role in the run's records, and
  its `label` and `description` are the words a person sees for it
  (`agents/FR-473`). A
  step's `requires`, `ensures`, `invariant`, `outcomes` and `untested` are
  its contract (`verification/FR-002`, `verification/FR-005`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Flow.Dsl
  alias Lagrange.Engine.Flow.Step

  @model_schema for option <- Step.model_options(),
                    do: {option, [type: :any, doc: "An option of the model executor."]}

  @words_schema [
    label: [type: :string, doc: "What a person sees for the step; its name in words when absent."],
    description: [type: :string, doc: "What the step does, in a person's words."],
    shared?: [
      type: :boolean,
      default: false,
      doc: "Another pipeline may declare a step or role of this name with the same words."
    ]
  ]

  @was_schema [
    was: [
      type: {:list, :atom},
      default: [],
      doc:
        "The names the step had before; runs recorded under them resume here (`agents/FR-543`)."
    ]
  ]

  @ask_schema [
    ask: [
      type: :atom,
      doc: "A gate of the `gates` section the step parks on once it finishes (`agents/FR-476`)."
    ],
    inputs: [
      type: {:list, :atom},
      doc: "The earlier steps whose results the step reads; every earlier step when absent."
    ]
  ]

  @step_schema [
                 name: [type: :atom, required: true],
                 run: [type: :atom, doc: "A module implementing `Lagrange.Engine.Flow.Step`."],
                 executor: [
                   type: :any,
                   doc: "`:model`, `{:tool, name}` or `{:action, resource, action}`."
                 ],
                 pure: [
                   type: :boolean,
                   default: false,
                   doc: "Runs in its chain's job, unrecorded until the chain ends."
                 ],
                 compensate: [type: :atom, doc: "A module whose `compensate/2` undoes the step."],
                 attempts: [type: :pos_integer, default: 3],
                 next: [type: :atom, doc: "The step after this one, or `:complete`."],
                 requires: [
                   type: :any,
                   doc:
                     "`{module, function}` or a remote capture, called as `(state, context)` before the body."
                 ],
                 ensures: [
                   type: :any,
                   doc:
                     "`{module, function}` or a remote capture, called as `(result, state)` after `{:ok, map}`."
                 ],
                 invariant: [
                   type: :any,
                   doc:
                     "`{module, function}` or a remote capture, called as `(state, context)` once the result is in the state."
                 ],
                 outcomes: [
                   type: {:list, :any},
                   doc:
                     "The step's paths, drawn from `:ok`, `{:retry, reason}` and `{:error, reason}`."
                 ],
                 untested: [type: :string, doc: "Why the step has no examples."],
                 variants: [
                   type: :pos_integer,
                   doc: "Runs the step this many times on distinct seeds and asks which to keep."
                 ],
                 every: [
                   type: :pos_integer,
                   default: 60_000,
                   doc: "Milliseconds between polls of a submitted job."
                 ],
                 deadline: [
                   type: {:or, [:pos_integer, {:tuple, [:module, :atom]}]},
                   doc:
                     "Milliseconds a submitted job may take, or `{module, function}` answering the moment it must end by (`engine/FR-558`)."
                 ],
                 queue: [
                   type: :atom,
                   doc: "The Oban queue the step's job runs on; the stage worker's when unset."
                 ]
               ] ++ @ask_schema ++ @words_schema ++ @was_schema ++ @model_schema

  @step %Spark.Dsl.Entity{
    name: :step,
    describe: "A step that runs its executor once and records its result.",
    examples: [
      "step :reserve, run: MyApp.Steps.Reserve, compensate: MyApp.Steps.Reserve, queue: :stock"
    ],
    target: Step,
    args: [:name],
    auto_set_fields: [kind: :step],
    schema: @step_schema
  }

  @map %Spark.Dsl.Entity{
    name: :map,
    describe: "One child stage per item of an earlier step's list, joined once.",
    examples: [
      """
      map :scripts, over: {:outline, "scenes"}, max_concurrency: 2 do
        step :write, run: MyApp.Steps.Write
      end
      """
    ],
    target: Step,
    args: [:name],
    auto_set_fields: [kind: :map],
    entities: [steps: [@step]],
    schema:
      [
        name: [type: :atom, required: true],
        over: [type: :any, required: true, doc: "`{step, key}`: the list to map over."],
        max_concurrency: [type: :pos_integer, default: 4],
        max: [
          type: :pos_integer,
          doc: "The most items a start's estimate counts when the input does not fix them."
        ],
        attempts: [type: :pos_integer, default: 3],
        next: [type: :atom]
      ] ++ @ask_schema ++ @words_schema ++ @was_schema
  }

  @wait %Spark.Dsl.Entity{
    name: :wait,
    describe: "Waits for a condition, a signal or a timer, checked by the engine's clock.",
    examples: [
      "wait :payment, on: {:signal, :paid}, deadline: :timer.hours(24), on_deadline: :remind"
    ],
    target: Step,
    args: [:name],
    auto_set_fields: [kind: :wait],
    schema:
      [
        name: [type: :atom, required: true],
        until: [type: :any, doc: "`{module, function}` called as `(state, context)`."],
        on: [type: :any, doc: "`{:signal, name}` or `{:timer, ms}`."],
        every: [type: :pos_integer, default: 60_000, doc: "Milliseconds between checks."],
        deadline: [
          type: {:or, [:pos_integer, {:tuple, [:module, :atom]}]},
          doc:
            "Milliseconds after the wait began, or `{module, function}` answering the moment (`engine/FR-558`)."
        ],
        on_deadline: [type: :atom, doc: "The step a run past the deadline continues at."],
        attempts: [type: :pos_integer, default: 3],
        next: [type: :atom]
      ] ++ @words_schema ++ @was_schema
  }

  @branch %Spark.Dsl.Entity{
    name: :branch,
    describe: "Continues at the first arm whose `{module, function}` holds, else at `else`.",
    examples: ["branch :size, when: [large: {MyApp.Orders, :large?}], else: :small"],
    target: Step,
    args: [:name],
    auto_set_fields: [kind: :branch, pure: true],
    schema:
      [
        name: [type: :atom, required: true],
        when: [type: :keyword_list, required: true, doc: "`[step: {module, function}]`."],
        else: [type: :atom, required: true]
      ] ++ @words_schema ++ @was_schema
  }

  @child %Spark.Dsl.Entity{
    name: :flow,
    describe: "A child run of another flow on this run's input.",
    examples: ["flow :invoice, MyApp.InvoiceFlow, parent: :cancel"],
    target: Step,
    args: [:name, :flow],
    auto_set_fields: [kind: :flow],
    schema:
      [
        name: [type: :atom, required: true],
        flow: [type: :atom, required: true],
        parent: [type: {:in, [:cancel, :detach]}, default: :cancel],
        detached: [
          type: :boolean,
          default: false,
          doc: "The parent goes on without waiting, and reads the child at `joins_at`."
        ],
        joins_at: [type: :atom, doc: "The later step that reads a detached child's outcome."],
        forwards: [
          type: {:list, :atom},
          default: [],
          doc: "The signals the parent hands on to a detached child."
        ],
        attempts: [type: :pos_integer, default: 3],
        next: [type: :atom]
      ] ++ @words_schema ++ @was_schema
  }

  @retire %Spark.Dsl.Entity{
    name: :retire,
    describe:
      "A step the flow no longer has; runs recorded at it resume at `resume_at` (`agents/FR-543`).",
    examples: ["retire :enrich, resume_at: :publish"],
    target: Dsl.Retire,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      resume_at: [type: :atom, required: true, doc: "The step those runs continue at."]
    ]
  }

  @flow %Spark.Dsl.Section{
    name: :flow,
    describe: "The steps of the flow, in run order.",
    examples: [
      """
      flow do
        step :reserve, run: MyApp.Steps.Reserve
        wait :payment, on: {:signal, :paid}
        step :ship, run: MyApp.Steps.Ship
      end
      """
    ],
    entities: [@step, @map, @wait, @branch, @child, @retire]
  }

  @start_form %Spark.Dsl.Section{
    name: :start_form,
    describe:
      "The form a person starts the flow from (`agents/FR-482`), in the inputs and choices of a gate.",
    examples: [
      """
      start_form do
        title "Write an ad"
        input :topic, :string, label: "Topic"
      end
      """
    ],
    schema: [
      title: [type: :string, doc: "What the catalog calls the flow."],
      description: [type: :string, default: ""]
    ],
    entities: Lagrange.Engine.Pipeline.Dsl.Extension.fields()
  }

  @setting_words [
    label: [type: :string, doc: "What a person sees for the key; its name in words when absent."],
    description: [type: :string, doc: "What the key changes, in a person's words."]
  ]

  @setting %Spark.Dsl.Entity{
    name: :setting,
    describe: "A typed key a tenant may set, with its code default (`engine/FR-552`).",
    examples: ["setting :threshold, :decimal, default: 0"],
    target: Dsl.Setting,
    args: [:name, :type],
    schema:
      [
        name: [type: :atom, required: true],
        type: [type: :any, required: true, doc: "An Ash type, such as `:decimal`."],
        constraints: [type: :keyword_list, default: [], doc: "The Ash type's constraints."],
        default: [type: :any, required: true, doc: "The value a run takes when no row sets it."]
      ] ++ @setting_words
  }

  @choice %Spark.Dsl.Entity{
    name: :choice,
    describe:
      "A choice among the flow's coded variants, which a `branch` reads from its context (`engine/FR-552`).",
    examples: ["choice :route, [:single, :two_level], default: :single"],
    target: Dsl.Choice,
    args: [:name, :values],
    schema:
      [
        name: [type: :atom, required: true],
        values: [type: {:list, :atom}, required: true, doc: "The values a tenant may pick."],
        default: [type: :atom, doc: "The value a run takes when no row sets it."]
      ] ++ @setting_words
  }

  @settings %Spark.Dsl.Section{
    name: :settings,
    describe:
      "What a tenant may set for the flow, as a versioned row a run pins at admission (`engine/FR-552`).",
    examples: [
      """
      settings do
        policy MyApp.Checks.Manager
        setting :threshold, :decimal, default: 0
      end
      """
    ],
    schema: [
      policy: [
        type: :atom,
        doc:
          "An `Ash.Policy.SimpleCheck` the settings row is written and read through; none lets only an operator write."
      ]
    ],
    entities: [@setting, @choice]
  }

  @compensates %Spark.Dsl.Entity{
    name: :compensates,
    target: Dsl.Compensates,
    args: [:step],
    describe:
      "Running the step and its compensation, over a drawn sequence of inputs, leaves the state before it (`verification/FR-1244`).",
    examples: ["compensates :reserve, input: {Stock.Generators, :reserve}, over: [Stock]"],
    schema: [
      step: [type: :atom, required: true, doc: "The step that declares a compensation."],
      input: [
        type: :any,
        doc: "A `{Module, :fun}` answering a generator of the flow's input; `%{}` when absent."
      ],
      over: [
        type: {:wrap_list, :atom},
        doc:
          "The domains or resources whose tenant rows are the state; every domain of the flow's application when absent."
      ]
    ]
  }

  @verification %Spark.Dsl.Section{
    name: :verification,
    describe: "The laws the flow's steps keep.",
    examples: ["verification do\n  compensates :reserve\nend"],
    entities: [@compensates]
  }

  use Spark.Dsl.Extension,
    sections: [@flow, @start_form, @settings, @verification],
    transformers: [
      Dsl.Transformers.BuildSteps,
      Dsl.Transformers.ProcessDefaults,
      Dsl.Transformers.Check
    ],
    verifiers: [Dsl.Verifiers.StepsResolve, Dsl.Verifiers.CompensatesResolve]
end
