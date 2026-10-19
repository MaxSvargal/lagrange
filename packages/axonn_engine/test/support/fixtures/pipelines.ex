defmodule Axonn.Engine.Test.Pipelines do
  @moduledoc "The registry a standalone package test run names (`agents/FR-475`)."
  use Axonn.Engine.Registry,
    default: Axonn.Engine.Test.EchoPipeline,
    pipelines: [
      Axonn.Engine.Test.EchoPipeline,
      Axonn.Engine.Test.FixtureProduct,
      Axonn.Engine.Test.DurablePipeline,
      Axonn.Engine.Test.ArtifactPipeline,
      Axonn.Engine.Test.ReusePipeline,
      Axonn.Engine.Test.AskPipeline,
      Axonn.Engine.Test.ToolFivePipeline,
      Axonn.Engine.Test.Flows.Fanout,
      Axonn.Engine.Test.Flows.Saga,
      Axonn.Engine.Test.Flows.StuckSaga,
      Axonn.Engine.Test.Flows.Waits,
      Axonn.Engine.Test.Flows.Signals,
      Axonn.Engine.Test.Flows.Checkpoint,
      Axonn.Engine.Test.Flows.PureChain,
      Axonn.Engine.Test.Flows.PureFive,
      Axonn.Engine.Test.Flows.PlainFive,
      Axonn.Engine.Test.Flows.Act,
      Axonn.Engine.Test.Flows.Branches,
      Axonn.Engine.Test.Flows.Child,
      Axonn.Engine.Test.Flows.Parent,
      Axonn.Engine.Test.Flows.DetachedParent,
      Axonn.Engine.Test.Flows.Drifting,
      Axonn.Engine.Test.Flows.Observed
    ],
    retired: []
end
