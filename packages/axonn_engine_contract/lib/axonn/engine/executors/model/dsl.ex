defmodule Axonn.Engine.Executors.Model.Dsl do
  @moduledoc """
  The model executor's `model` section (`agents/FR-461`): `role_options`
  per role. A role's own model options move here at build time.
  """

  alias Axonn.Engine.Executors.Model.RoleOptions

  @role_options %Spark.Dsl.Entity{
    name: :role_options,
    describe: "The options the model executor reads for one role's calls.",
    target: RoleOptions,
    args: [:role],
    schema: [
      role: [type: :atom, required: true],
      subjects: [type: {:list, :string}, default: []],
      grants: [type: {:in, [:run, :none]}, default: :none],
      measured_by: [type: {:in, [:size, nil]}, default: nil],
      judges: [type: :boolean, default: false],
      escalates_to: [type: :any, default: nil],
      draft_keys: [type: {:list, :string}, default: []],
      continues_plan: [type: :boolean, default: false],
      prompt_sections: [type: {:list, :atom}, default: []],
      suggests_profile: [type: :boolean, default: false],
      droughts: [type: :boolean, default: false]
    ]
  }

  @model %Spark.Dsl.Section{
    name: :model,
    describe: "The model executor's options, per role.",
    entities: [@role_options]
  }

  use Spark.Dsl.Extension,
    sections: [@model],
    transformers: [Axonn.Engine.Executors.Model.Transformers.MoveModelOptions]
end
