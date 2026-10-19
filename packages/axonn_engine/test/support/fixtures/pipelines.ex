defmodule Axonn.Engine.Test.Pipelines do
  @moduledoc "The registry a standalone package test run names (`agents/FR-475`)."
  use Axonn.Engine.Registry,
    default: Axonn.Engine.Test.EchoPipeline,
    pipelines: [
      Axonn.Engine.Test.EchoPipeline,
      Axonn.Engine.Test.FixtureProduct,
      Axonn.Engine.Test.DurablePipeline,
      Axonn.Engine.Test.ArtifactPipeline
    ],
    retired: []
end
