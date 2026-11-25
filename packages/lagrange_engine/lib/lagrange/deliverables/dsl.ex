defmodule Lagrange.Deliverables.Dsl do
  @moduledoc "The `deliverables` section of a deliverables declaration (`agents/FR-489`)."
  @moduledoc tier: :internal

  alias Lagrange.Deliverables.{Deliver, Flow}

  @deliver %Spark.Dsl.Entity{
    name: :deliver,
    describe: "An artifact type the flow hands to a person, and its file name pattern.",
    examples: ["deliver :video, name: \"{product}-{format}\""],
    target: Deliver,
    args: [:type],
    schema: [
      type: [type: :atom, required: true, doc: "The artifact type."],
      name: [
        type: :string,
        required: true,
        doc:
          "The file name pattern: `{placeholder}`s over the run's inputs, `index`, `key` and `variant`."
      ]
    ]
  }

  @flow %Spark.Dsl.Entity{
    name: :flow,
    describe: "A flow, by its name or its module, and the deliverables it hands over.",
    examples: [
      """
      flow :ad do
        deliver :video, name: "{product}-{format}"
      end
      """
    ],
    target: Flow,
    args: [:name],
    entities: [delivers: [@deliver]],
    schema: [name: [type: :atom, required: true]]
  }

  @deliverables %Spark.Dsl.Section{
    name: :deliverables,
    describe: "The flows whose artifacts are handed to a person.",
    examples: [
      """
      deliverables do
        flow :ad do
          deliver :video, name: "{product}-{format}"
          deliver :cover, name: "{product}-cover"
        end
      end
      """
    ],
    entities: [@flow]
  }

  use Spark.Dsl.Extension,
    sections: [@deliverables],
    transformers: [
      Lagrange.Deliverables.Transformers.Check,
      Lagrange.Deliverables.Transformers.Define
    ]
end
