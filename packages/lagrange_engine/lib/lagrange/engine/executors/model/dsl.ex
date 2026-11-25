defmodule Lagrange.Engine.Executors.Model.Dsl do
  @moduledoc """
  The model executor's `model` section (`agents/FR-461`): `role_options`
  per role, the one place a role's model options are declared.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Executors.Model.RoleOptions

  @role_options %Spark.Dsl.Entity{
    name: :role_options,
    describe: "The options the model executor reads for one role's calls.",
    examples: ["role_options :review, escalation: [judges: true], tools: [grants: :run]"],
    target: RoleOptions,
    args: [:role],
    schema: [role: [type: :atom, required: true]] ++ Lagrange.Engine.RoleOptions.schema(:model)
  }

  @model %Spark.Dsl.Section{
    name: :model,
    describe: "The model executor's options, per role.",
    examples: [
      """
      model do
        role_options :review, escalation: [judges: true]
      end
      """
    ],
    entities: [@role_options]
  }

  use Spark.Dsl.Extension, sections: [@model]
end
