defmodule Lagrange.Engine.Pipeline.Dsl.Extension do
  @moduledoc """
  The sections of a pipeline declaration (`agents/FR-392`): its roles and
  passes, its stages, the checks they name, the gates and causes it adds to the
  engine's vocabulary, and the modules behind the run-wide seams.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Pipeline.Dsl

  @moved for option <- Lagrange.Engine.Flow.Step.model_options(),
             do: {option, [type: :any, doc: "Refused: declared in `model`'s `role_options`."]}

  @role %Spark.Dsl.Entity{
    name: :role,
    describe: "A role a stage runs, with the module implementing `Lagrange.Engine.Roles.Role`.",
    examples: ["role :write, module: MyApp.Roles.Write, label: \"Writing\""],
    target: Dsl.Role,
    args: [:name],
    schema:
      [
        name: [type: :atom, required: true],
        module: [type: :atom, doc: "The module implementing `Lagrange.Engine.Roles.Role`."],
        label: [type: :string, required: true],
        description: [type: :string, default: ""],
        unnamed_pass: [type: :atom, doc: "The pass a stage or job naming none runs."],
        not_implemented: [type: :string, doc: "Why the role has no module yet."],
        shared?: [
          type: :boolean,
          default: false,
          doc: "Whether another pipeline may declare the same name with the same words."
        ]
      ] ++ Lagrange.Engine.RoleOptions.schema(:role) ++ @moved
  }

  @retired_role %Spark.Dsl.Entity{
    name: :retired_role,
    describe: "A role rows recorded before a merge still carry; nothing writes it.",
    examples: ["retired_role :draft, reads_as: :write, label: \"Drafting\""],
    target: Dsl.Role,
    args: [:name],
    auto_set_fields: [retired?: true],
    schema: [
      name: [type: :atom, required: true],
      reads_as: [type: :atom, required: true],
      pass: [type: :atom, doc: "The pass of `reads_as` a row of this role resumes at."],
      label: [type: :string, required: true],
      description: [type: :string, default: ""]
    ]
  }

  @pass %Spark.Dsl.Entity{
    name: :pass,
    describe: "A named pass of a role that runs more than once.",
    examples: ["pass :revision, label: \"Revising\""],
    target: Dsl.Pass,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      label: [type: :string, required: true],
      description: [type: :string, default: ""],
      shared?: [
        type: :boolean,
        default: false,
        doc: "Whether another pipeline may declare the same name with the same words."
      ]
    ]
  }

  @artifact %Spark.Dsl.Entity{
    name: :artifact,
    describe: "A type of output a stage or gate produces (`engine/FR-399`).",
    examples: [
      "artifact :plan, label: \"Plan\", stored: :inline, extract: {MyApp.Plans, :extract}"
    ],
    target: Dsl.Artifact,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      label: [type: :string],
      description: [type: :string, default: ""],
      stored: [
        type: :any,
        default: :inline,
        doc: "`:inline`, `:object`, `{:record, resource}` or `:unrecorded`."
      ],
      reason: [type: :string, doc: "Why an `:unrecorded` type is not recorded."],
      supplied: [type: :boolean, default: false, doc: "Given at admission, not produced."],
      durable: [
        type: :boolean,
        default: false,
        doc: "Recorded in the producing transaction; a failure fails the action."
      ],
      extract: [type: :any, doc: "`{module, function}` called as `(run, stage_or_gate)`."],
      cast: [type: :any, doc: "`{module, function}` called as `(value)`."],
      preview: [type: :any, doc: "`{module, function}` called as `(artifact)`."],
      diff: [type: :any, doc: "`{module, function}` called as `(artifact, artifact)`."],
      reuse: [
        type: {:in, [:never, :by_key]},
        default: :never,
        doc: "`:by_key` lets a later stage with the same key take the stored artifact."
      ],
      fingerprint: [
        type: :any,
        doc:
          "`{module, function}` called as `(run, stage)`; stands in for an unrecorded type in a key."
      ]
    ]
  }

  @retired_artifact %Spark.Dsl.Entity{
    name: :retired_artifact,
    describe: "A type rows recorded before it was removed still carry; nothing produces it.",
    examples: ["retired_artifact :outline, label: \"Outline\""],
    target: Dsl.Artifact,
    args: [:name],
    auto_set_fields: [retired?: true, stored: :unrecorded],
    schema: [
      name: [type: :atom, required: true],
      label: [type: :string],
      description: [type: :string, default: ""]
    ]
  }

  @artifacts %Spark.Dsl.Section{
    name: :artifacts,
    describe: "The artifact types the stages and gates name.",
    examples: [
      """
      artifacts do
        artifact :plan, label: "Plan", extract: {MyApp.Plans, :extract}
      end
      """
    ],
    entities: [@artifact, @retired_artifact]
  }

  @roles %Spark.Dsl.Section{
    name: :roles,
    describe: "The roles and passes the stages name.",
    examples: [
      """
      roles do
        role :write, module: MyApp.Roles.Write, label: "Writing"
        pass :revision, label: "Revising"
      end
      """
    ],
    entities: [@role, @retired_role, @pass]
  }

  @stage %Spark.Dsl.Entity{
    name: :stage,
    describe: "One stage of the pipeline, in run order.",
    examples: ["stage :write, next: {:role, :review}, produces: [:plan], after: [:complete_plan]"],
    target: Dsl.StageEntity,
    args: [:role, {:optional, :pass}],
    schema: [
      role: [type: :atom, required: true],
      pass: [type: :atom],
      next: [type: :any, required: true, doc: "Where the finished stage sends the run."],
      gate: [type: :atom],
      asks: [type: :atom],
      guard: [type: :any],
      opener: [type: :any],
      salvage: [type: :any],
      after: [
        type: {:list, :atom},
        default: [],
        doc: "The checks judged once the stage finished, by name."
      ],
      preconditions: [
        type: {:list, :atom},
        default: [],
        doc: "The checks judged before the stage begins, by name."
      ],
      consumes: [type: {:list, :atom}, default: [], doc: "The artifact types the stage reads."],
      produces: [type: {:list, :atom}, default: [], doc: "The artifact types the stage authors."],
      proposes: [
        type: {:list, :atom},
        default: [],
        doc: "The artifact types the stage proposes a revision of."
      ],
      preflight: [type: {:list, :any}, default: []],
      effects: [type: {:list, :any}, default: []],
      reply: [type: {:in, [:text, :schema]}, default: :text],
      executor: [
        type: :any,
        default: :model,
        doc: "`:model`, or `{:tool, name}` naming a tool of the `tools` section."
      ],
      implementation: [
        type: :atom,
        doc: "The module implementing `Lagrange.Engine.Roles.Role`, when the role names none."
      ],
      ladder: [type: :atom, doc: "The effort ladder the stage's calls climb, by name."]
    ]
  }

  @retired_stage %Spark.Dsl.Entity{
    name: :retired_stage,
    describe: "A stage runs recorded before it was removed still carry, read as `reads_as`.",
    examples: ["retired_stage :draft, reads_as: :write, label: \"Drafting\""],
    target: Dsl.RetiredStage,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      reads_as: [type: :atom, required: true],
      label: [type: :string],
      description: [type: :string, default: ""]
    ]
  }

  @pipeline %Spark.Dsl.Section{
    name: :pipeline,
    describe: "The stages a run moves through.",
    examples: [
      """
      pipeline do
        stage :write, next: {:role, :review}, produces: [:plan]
        stage :review, next: :complete, consumes: [:plan]
      end
      """
    ],
    schema: [
      preflight: [
        type: {:list, :any},
        default: [],
        doc: "Hooks run before every stage, ahead of the stage's own."
      ],
      workspace_precondition: [
        type: :atom,
        doc: "The check a stage declares as a precondition when it works in the run's workspace."
      ]
    ],
    entities: [@stage, @retired_stage]
  }

  @check %Spark.Dsl.Entity{
    name: :check,
    describe: "A verdict the engine judges, records and routes (`agents/FR-409`).",
    examples: ["check :complete_plan, judges: :plan, implementation: MyApp.Checks.CompletePlan"],
    target: Dsl.CheckEntity,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      judges: [type: :atom, required: true, doc: "The artifact type judged, or `:run`."],
      implementation: [
        type: :atom,
        required: true,
        doc: "The module implementing `Lagrange.Engine.Check`."
      ],
      blocking: [type: :boolean, default: true],
      send_back: [
        type: :any,
        doc:
          "`{module, function}` called as `(run, stage)`, answering the step a failure goes back to."
      ],
      hold_at: [type: :atom, doc: "The gate a failed precondition holds the stage at."],
      refuses_on: [
        type: :any,
        doc: "`{harm, cause}`: the run ends with `cause` when this check fails."
      ],
      records: [
        type: {:list, :atom},
        default: [],
        doc: "The run event kinds the implementation's `recorded/1` writes."
      ]
    ]
  }

  @checks %Spark.Dsl.Section{
    name: :checks,
    describe: "The verdicts the stages name in `preconditions` and `after`.",
    examples: [
      """
      checks do
        check :complete_plan, judges: :plan, implementation: MyApp.Checks.CompletePlan
      end
      """
    ],
    entities: [@check]
  }

  @gate_input %Spark.Dsl.Entity{
    name: :input,
    describe: "A typed value the gate asks for, cast and constrained by its Ash type.",
    examples: [
      "input :copies, :integer, constraints: [min: 1, max: 5], default: 1, label: \"Copies\""
    ],
    target: Dsl.Gate.Input,
    args: [:name, :type],
    schema: [
      name: [type: :atom, required: true],
      type: [type: :any, required: true, doc: "Any type `Ash.Type.get_type/1` resolves."],
      label: [type: :string],
      constraints: [type: :keyword_list, default: [], doc: "The type's constraints."],
      default: [type: :any, doc: "A value, or `{module, function}` called as `(run)`."],
      optional?: [type: :boolean, default: false]
    ]
  }

  @gate_choice %Spark.Dsl.Entity{
    name: :choose,
    describe: "A pick among options the gate reads from the run.",
    examples: ["choose :tone, from: {MyApp.Tones, :options}, label: \"Tone\""],
    target: Dsl.Gate.Choice,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      label: [type: :string],
      from: [
        type: :any,
        required: true,
        doc:
          "`{module, function}` called as `(run)`, answering `%{id, label, preview}` maps; " <>
            "on a flow step's ask, `:upstream` (the steps it reads) or `:variants`."
      ],
      many?: [type: :boolean, default: false],
      default: [type: :any, doc: "`:all`, an option id, or `{module, function}`."],
      optional?: [type: :boolean, default: false]
    ]
  }

  @gate_action %Spark.Dsl.Entity{
    name: :action,
    describe: "A way to answer the gate, and where it sends the run.",
    examples: ["action :redo, label: \"Draft again\", inputs: [], effect: {:reruns, :write}"],
    target: Dsl.Gate.Action,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      label: [type: :string, required: true],
      style: [type: {:in, [:primary, :secondary, :danger]}, default: :secondary],
      inputs: [
        type: :any,
        default: :all,
        doc: "`:all`, or the names of the inputs and choices the action takes."
      ],
      effect: [
        type: :any,
        default: :resume,
        doc: "`:resume`, `{:reruns, role}`, `{:skip_to, stage}` or `:cancel`."
      ]
    ]
  }

  @gate %Spark.Dsl.Entity{
    name: :gate,
    describe: "A decision a run can stop for, with the sentence a person reads.",
    examples: [
      """
      gate :review do
        label "Waiting for you to review the draft"
        action :approve, label: "Approve", style: :primary
      end
      """
    ],
    target: Dsl.Gate,
    args: [:name],
    entities: [inputs: [@gate_input], choices: [@gate_choice], actions: [@gate_action]],
    schema: [
      name: [type: :atom, required: true],
      as: [type: {:in, [nil, :modal, :inline, :choice, :buttons]}, default: nil],
      render: [type: :atom, doc: "A module with `render/1` that draws the gate."],
      label: [
        type: :string,
        doc: "The sentence a person reads; required of a registered pipeline's gate."
      ],
      description: [type: :string, default: ""],
      answer: [type: :any, doc: "`{module, function}` called as `(gate, decision, scope)`."],
      produces: [
        type: {:list, :atom},
        default: [],
        doc: "The artifact types deciding the gate produces."
      ],
      expires?: [
        type: :boolean,
        default: true,
        doc: "Whether an open gate of this kind expires after the configured wait."
      ],
      conversation: [
        type: :boolean,
        default: false,
        doc: "Whether the gate's questions and answers join the run's conversation."
      ],
      map: [
        type: :boolean,
        default: false,
        doc: "Whether a `map` step over the product's items feeds this gate."
      ],
      shared?: [
        type: :boolean,
        default: false,
        doc: "Whether another pipeline may declare the same name with the same words."
      ]
    ]
  }

  @gates %Spark.Dsl.Section{
    name: :gates,
    describe: "The gates this declaration adds to the gate kinds a run can open.",
    examples: [
      """
      gates do
        gate :review do
          label "Waiting for you to review the draft"
          action :approve, label: "Approve", style: :primary
        end
      end
      """
    ],
    entities: [@gate]
  }

  @cause %Spark.Dsl.Entity{
    name: :cause,
    describe: "A cause a run can end with that only this declaration produces.",
    examples: ["cause :unsigned, label: \"The contract was never signed\""],
    target: Dsl.Cause,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      label: [type: :string, required: true],
      description: [type: :string, default: ""],
      shared?: [
        type: :boolean,
        default: false,
        doc: "Whether another pipeline may declare the same name with the same words."
      ]
    ]
  }

  @causes %Spark.Dsl.Section{
    name: :causes,
    describe: "The causes this declaration adds to the causes a run can end with.",
    examples: [
      """
      causes do
        cause :unsigned, label: "The contract was never signed"
      end
      """
    ],
    entities: [@cause]
  }

  @route %Spark.Dsl.Entity{
    name: :route,
    describe: "A route a run can take, and the step a run on it starts at.",
    examples: ["route :report, start: :write"],
    target: Dsl.Route,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      start: [
        type: :any,
        doc: "A role, a `{role, pass}` pair, or `nil` for a parked route."
      ],
      parked: [
        type: :string,
        doc:
          "Why a run on this route runs no stage: it starts at none, and a replay " <>
            "of one is refused with this reason."
      ],
      shared?: [
        type: :boolean,
        default: false,
        doc: "Whether another pipeline may declare the same name with the same words."
      ]
    ]
  }

  @routes %Spark.Dsl.Section{
    name: :routes,
    describe: "The routes this pipeline owns (`agents/FR-282`).",
    examples: [
      """
      routes do
        route :report, start: :write
        route :imported, parked: "Imported runs are read only"
      end
      """
    ],
    entities: [@route]
  }

  @tool %Spark.Dsl.Entity{
    name: :tool,
    describe: "A tool a stage runs or a model call is served over MCP (`engine/FR-414`).",
    examples: ["tool :search, implementation: MyApp.Tools.Search, mcp: true"],
    target: Dsl.Tool,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      implementation: [
        type: :atom,
        required: true,
        doc: "The module implementing `Lagrange.Engine.Tool`."
      ],
      mcp: [type: :boolean, default: false, doc: "Served to a run's model calls over MCP."]
    ]
  }

  @tools %Spark.Dsl.Section{
    name: :tools,
    describe: "The tools the stages and the MCP server name, in the order they are listed.",
    examples: [
      """
      tools do
        tool :search, implementation: MyApp.Tools.Search, mcp: true
      end
      """
    ],
    entities: [@tool]
  }

  @identity %Spark.Dsl.Section{
    name: :identity,
    top_level?: true,
    describe: "The name a run records for this pipeline (`agents/FR-393`).",
    examples: [
      """
      pipeline_name :report
      capacity stage_cap: 4, holds_tenant_slot?: true
      """
    ],
    schema: [
      pipeline_name: [type: :atom, doc: "The name stored on every run of this pipeline."],
      conversation: [
        type: :boolean,
        doc:
          "Whether a run of this pipeline belongs to a thread (`agents/FR-398`); true, or false for a flow with no model step (`engine/FR-562`)."
      ],
      default_run_kind: [
        type: :atom,
        doc: "The kind of a run that reached no stage of a role declaring `run_kind`."
      ],
      on_bound: [
        type: {:in, [:fail, :park]},
        default: :fail,
        doc:
          "What a spent verification bound does (`engine/FR-561`): `:fail` ends the run `:verification_exhausted`, `:park` opens a `:bound_spent` gate carrying the last verdict."
      ],
      capacity: [
        type: :keyword_list,
        default: [],
        doc:
          "The pipeline's stage slots and whether its runs take a tenant slot (`agents/FR-397`).",
        keys: [
          stage_cap: [type: :any, doc: "A positive integer, or an MFA read at boot."],
          holds_tenant_slot?: [
            type: :boolean,
            doc: "True, or false for a flow with no model step (`engine/FR-562`)."
          ]
        ]
      ]
    ]
  }

  @lifecycle %Spark.Dsl.Section{
    name: :lifecycle,
    describe: "What the product does when the engine pauses, ends or restores a run.",
    examples: [
      """
      lifecycle do
        module MyApp.Lifecycle
        invariants [MyApp.Invariants.OneOwner]
      end
      """
    ],
    schema: [
      module: [type: :atom, doc: "Implements `Lagrange.Engine.Lifecycle`."],
      restore: [type: :atom, doc: "Implements `Lagrange.Engine.Restorable`."],
      invariants: [
        type: {:list, :atom},
        default: [],
        doc: "Modules implementing `Lagrange.Engine.Invariant`, in the order a pass runs them."
      ]
    ]
  }

  @prompt %Spark.Dsl.Section{
    name: :prompt,
    describe: "What the prompts read from the product.",
    examples: [
      """
      prompt do
        module MyApp.PromptSource
      end
      """
    ],
    schema: [
      module: [type: :atom, doc: "Implements `Lagrange.Engine.PromptSource`."],
      fragments: [
        type: {:list, :atom},
        doc:
          "Modules that `use Lagrange.Engine.Prompt.Fragments`: the prompt subjects the product ships."
      ]
    ]
  }

  @layer %Spark.Dsl.Entity{
    name: :layer,
    describe: "A profile layer the product adds to the engine's.",
    examples: ["layer :campaign, scope: :project, after: :tenant"],
    target: Dsl.Layer,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      scope: [type: {:in, [:run, :project, :tenant]}, required: true],
      after: [type: :atom, required: true, doc: "The layer this one resolves after."]
    ]
  }

  @profile %Spark.Dsl.Section{
    name: :profile,
    describe: "The product's profile defaults.",
    examples: [
      """
      profile do
        module MyApp.ProfileSource
        layer :campaign, scope: :project, after: :tenant
      end
      """
    ],
    schema: [module: [type: :atom, doc: "Implements `Lagrange.Engine.ProfileSource`."]],
    entities: [@layer]
  }

  @observe %Spark.Dsl.Section{
    name: :observe,
    describe: "What the admin's map of a run shows from the product.",
    examples: [
      """
      observe do
        module MyApp.Observer
      end
      """
    ],
    schema: [module: [type: :atom, doc: "Implements `Lagrange.Engine.Observer`."]]
  }

  use Spark.Dsl.Extension,
    sections: [
      @identity,
      @roles,
      @artifacts,
      @tools,
      @checks,
      @pipeline,
      @routes,
      @gates,
      @causes,
      @lifecycle,
      @prompt,
      @profile,
      @observe
    ],
    transformers: [Dsl.Transformers.BuildStages, Dsl.Transformers.Check],
    verifiers: [
      Dsl.Verifiers.SuccessorsDeclared,
      Dsl.Verifiers.RolesImplemented,
      Dsl.Verifiers.HooksExist,
      Dsl.Verifiers.ChecksDeclared,
      Dsl.Verifiers.ArtifactsDeclared,
      Dsl.Verifiers.ArtifactStorage,
      Dsl.Verifiers.ArtifactsFlow,
      Dsl.Verifiers.OneProducer,
      Dsl.Verifiers.ExecutorsDeclared,
      Dsl.Verifiers.ReuseEligible,
      Dsl.Verifiers.CapabilitiesDeclared,
      Dsl.Verifiers.GateAsks
    ]

  @doc false
  def fields, do: [@gate_input, @gate_choice]
end
