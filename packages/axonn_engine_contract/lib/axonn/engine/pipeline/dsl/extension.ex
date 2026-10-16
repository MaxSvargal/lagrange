defmodule Axonn.Engine.Pipeline.Dsl.Extension do
  @moduledoc """
  The sections of a pipeline declaration (`agents/FR-392`): its roles and
  passes, its stages, the checks they name, the gates and causes it adds to the
  engine's vocabulary, and the modules behind the run-wide seams.
  """

  alias Axonn.Engine.Pipeline.Dsl

  @role %Spark.Dsl.Entity{
    name: :role,
    describe: "A role a stage runs, with the module implementing `Axonn.Engine.Roles.Role`.",
    target: Dsl.Role,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      module: [type: :atom, doc: "The module implementing `Axonn.Engine.Roles.Role`."],
      label: [type: :string, required: true],
      description: [type: :string, default: ""],
      unnamed_pass: [type: :atom, doc: "The pass a stage or job naming none runs."],
      not_implemented: [type: :string, doc: "Why the role has no module yet."],
      subjects: [
        type: {:list, :string},
        default: [],
        doc: "The profile subjects the role's model calls resolve (`design/FR-432`)."
      ],
      shared?: [
        type: :boolean,
        default: false,
        doc: "Whether another pipeline may declare the same name with the same words."
      ],
      grants: [
        type: {:in, [:run, :none]},
        default: :none,
        doc: "`:run` grants the role's calls the run ceilings."
      ],
      workspace: [
        type: {:in, [:writes, :reads]},
        default: :reads,
        doc: "`:writes` marks the role that edits the run's workspace."
      ],
      measured_by: [
        type: {:in, [:size, nil]},
        default: nil,
        doc: "`:size` measures the role's stages against the size bounds."
      ],
      judges: [type: :boolean, default: false, doc: "The role judges the run's acceptance."],
      escalates_to: [
        type: :any,
        default: nil,
        doc: "`{role, pass}`: the step a run of this role escalates to."
      ],
      draft_keys: [
        type: {:list, :string},
        default: [],
        doc: "The plan keys an escalation hands the role escalated to, as `\"draft\"`."
      ],
      continues_plan: [
        type: :boolean,
        default: false,
        doc: "The role's calls continue the run's plan."
      ],
      prompt_sections: [
        type: {:list, :atom},
        default: [],
        doc: "The engine prompt sections the role's prompt carries."
      ],
      suggests_profile: [
        type: :boolean,
        default: false,
        doc: "The role's stages suggest a profile change."
      ],
      droughts: [
        type: :boolean,
        default: false,
        doc: "The wall detector watches the role's turns for droughts."
      ],
      run_kind: [type: :atom, doc: "The kind of a run that reached a stage of this role."]
    ]
  }

  @retired_role %Spark.Dsl.Entity{
    name: :retired_role,
    describe: "A role rows recorded before a merge still carry; nothing writes it.",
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
    describe: "A type of output a stage or gate produces (`agents/FR-399`).",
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
    entities: [@artifact, @retired_artifact]
  }

  @roles %Spark.Dsl.Section{
    name: :roles,
    describe: "The roles and passes the stages name.",
    entities: [@role, @retired_role, @pass]
  }

  @stage %Spark.Dsl.Entity{
    name: :stage,
    describe: "One stage of the pipeline, in run order.",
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
        doc: "The module implementing `Axonn.Engine.Roles.Role`, when the role names none."
      ],
      ladder: [type: :atom, doc: "The effort ladder the stage's calls climb, by name."]
    ]
  }

  @retired_stage %Spark.Dsl.Entity{
    name: :retired_stage,
    describe: "A stage runs recorded before it was removed still carry, read as `reads_as`.",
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
    target: Dsl.CheckEntity,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      judges: [type: :atom, required: true, doc: "The artifact type judged, or `:run`."],
      implementation: [
        type: :atom,
        required: true,
        doc: "The module implementing `Axonn.Engine.Check`."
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
      ]
    ]
  }

  @checks %Spark.Dsl.Section{
    name: :checks,
    describe: "The verdicts the stages name in `preconditions` and `after`.",
    entities: [@check]
  }

  @gate_input %Spark.Dsl.Entity{
    name: :input,
    describe: "A typed value the gate asks for, cast and constrained by its Ash type.",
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
    target: Dsl.Gate.Choice,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      label: [type: :string],
      from: [
        type: :any,
        required: true,
        doc: "`{module, function}` called as `(run)`, answering `%{id, label, preview}` maps."
      ],
      many?: [type: :boolean, default: false],
      default: [type: :any, doc: "`:all`, an option id, or `{module, function}`."],
      optional?: [type: :boolean, default: false]
    ]
  }

  @gate_action %Spark.Dsl.Entity{
    name: :action,
    describe: "A way to answer the gate, and where it sends the run.",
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
      lanes: [
        type: :boolean,
        default: false,
        doc: "Whether the run's map draws the stages before this gate as a lane."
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
    entities: [@gate]
  }

  @cause %Spark.Dsl.Entity{
    name: :cause,
    describe: "A cause a run can end with that only this declaration produces.",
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
    entities: [@cause]
  }

  @route %Spark.Dsl.Entity{
    name: :route,
    describe: "A route a run can take, and the step a run on it starts at.",
    target: Dsl.Route,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      start: [
        type: :any,
        doc: "A role, a `{role, pass}` pair, or `nil` for a route that starts at no stage."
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
    entities: [@route]
  }

  @tool %Spark.Dsl.Entity{
    name: :tool,
    describe: "A tool a stage runs or a model call is served over MCP (`agents/FR-414`).",
    target: Dsl.Tool,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      implementation: [
        type: :atom,
        required: true,
        doc: "The module implementing `Axonn.Engine.Tool`."
      ],
      mcp: [type: :boolean, default: false, doc: "Served to a run's model calls over MCP."]
    ]
  }

  @tools %Spark.Dsl.Section{
    name: :tools,
    describe: "The tools the stages and the MCP server name, in the order they are listed.",
    entities: [@tool]
  }

  @identity %Spark.Dsl.Section{
    name: :identity,
    top_level?: true,
    describe: "The name a run records for this pipeline (`agents/FR-393`).",
    schema: [
      pipeline_name: [type: :atom, doc: "The name stored on every run of this pipeline."],
      conversation: [
        type: :boolean,
        default: true,
        doc: "Whether a run of this pipeline belongs to a thread (`agents/FR-398`)."
      ],
      default_run_kind: [
        type: :atom,
        doc: "The kind of a run that reached no stage of a role declaring `run_kind`."
      ],
      capacity: [
        type: :keyword_list,
        default: [],
        doc:
          "The pipeline's stage slots and whether its runs take a tenant slot (`agents/FR-397`).",
        keys: [
          stage_cap: [type: :any, doc: "A positive integer, or an MFA read at boot."],
          holds_tenant_slot?: [type: :boolean, default: true]
        ]
      ]
    ]
  }

  @lifecycle %Spark.Dsl.Section{
    name: :lifecycle,
    describe: "What the product does when the engine pauses, ends or restores a run.",
    schema: [
      module: [type: :atom, doc: "Implements `Axonn.Engine.Lifecycle`."],
      restore: [type: :atom, doc: "Implements `Axonn.Engine.Restorable`."],
      invariants: [
        type: {:list, :atom},
        default: [],
        doc: "Modules implementing `Axonn.Engine.Invariant`, in the order a pass runs them."
      ],
      survivors: [
        type: {:list, :string},
        default: [],
        doc: "Worker names whose jobs outlive a run's teardown."
      ]
    ]
  }

  @prompt %Spark.Dsl.Section{
    name: :prompt,
    describe: "What the prompts read from the product.",
    schema: [module: [type: :atom, doc: "Implements `Axonn.Engine.PromptSource`."]]
  }

  @layer %Spark.Dsl.Entity{
    name: :layer,
    describe: "A profile layer the product adds to the engine's.",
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
    schema: [module: [type: :atom, doc: "Implements `Axonn.Engine.ProfileSource`."]],
    entities: [@layer]
  }

  @observe %Spark.Dsl.Section{
    name: :observe,
    describe: "What the admin's map of a run shows from the product.",
    schema: [module: [type: :atom, doc: "Implements `Axonn.Engine.Observer`."]]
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
end
