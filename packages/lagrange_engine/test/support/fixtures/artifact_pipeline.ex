defmodule Lagrange.Engine.Test.ArtifactPipeline do
  @moduledoc """
  A pipeline whose stages produce and consume artifacts (`engine/FR-401`):
  `maker` produces `:plan` and `:steps`, `taker` consumes `:plan` and produces
  `:broken`, whose extract raises; `:draft` is retired. Registered in
  `config/test.exs` only.
  """
  use Lagrange.Engine.Pipeline.Dsl

  alias Lagrange.Engine.Test.ArtifactHooks

  pipeline_name(:artifact_probe)

  roles do
    role(:maker,
      label: "Making",
      description: "Makes a plan and its steps for the artifact probe to record.",
      not_implemented: "a probe: tests drive its stages"
    )

    role(:taker,
      label: "Taking",
      description: "Reads the probe's plan and produces the type whose extract raises.",
      not_implemented: "a probe: tests drive its stages"
    )
  end

  artifacts do
    artifact :plan do
      label("Plan")
      stored(:inline)
      extract({ArtifactHooks, :plan})
      preview({ArtifactHooks, :preview_goal})
    end

    artifact :steps do
      label("Steps")
      stored(:inline)
      extract({ArtifactHooks, :steps})
    end

    artifact :broken do
      label("Broken")
      stored(:inline)
      extract({ArtifactHooks, :broken})
    end

    retired_artifact(:draft, label: "Draft")
  end

  pipeline do
    stage(:maker, next: {:role, :taker}, produces: [:plan, :steps])
    stage(:taker, next: :complete, consumes: [:plan], produces: [:broken])
  end

  routes do
    route(:artifact_probe, start: :maker)
  end
end

defmodule Lagrange.Engine.Test.ArtifactHooks do
  @moduledoc "The probe pipelines' extract and preview hooks."

  @doc false
  def plan(_run, stage), do: {:ok, %{"goal" => (stage.output || %{})["goal"]}}

  @doc false
  def steps(_run, stage), do: {:ok, %{"steps" => (stage.plan || %{})["steps"] || []}}

  @doc false
  def broken(_run, _stage), do: raise(ArgumentError, "the probe's extract always raises")

  @doc false
  def preview_goal(artifact), do: to_string((artifact.content || %{})["goal"])

  @doc false
  def kept(_run, stage), do: explode_unless(stage, "kept")

  @doc false
  def loose(_run, stage), do: explode_unless(stage, "loose")

  defp explode_unless(stage, name) do
    if (stage.output || %{})["explode"] == name,
      do: raise(ArgumentError, "the probe's #{name} extract was told to explode"),
      else: {:ok, %{name => true}}
  end
end

defmodule Lagrange.Engine.Test.DurablePipeline do
  @moduledoc """
  A pipeline with one durable type and one loose one (`agents/FR-439`):
  `keeper` produces `:kept` (durable) and `:loose`; each extract raises when
  the output's `"explode"` names it. Registered in `config/test.exs` only.
  """
  use Lagrange.Engine.Pipeline.Dsl

  alias Lagrange.Engine.Test.ArtifactHooks

  pipeline_name(:durable_probe)

  roles do
    role(:keeper,
      label: "Keeping",
      description: "Produces one durable and one loose type for the durability probe.",
      not_implemented: "a probe: tests drive its stages"
    )
  end

  artifacts do
    artifact :kept do
      label("Kept")
      stored(:inline)
      durable(true)
      extract({ArtifactHooks, :kept})
    end

    artifact :loose do
      label("Loose")
      stored(:inline)
      extract({ArtifactHooks, :loose})
    end
  end

  pipeline do
    stage(:keeper, next: :complete, produces: [:kept, :loose])
  end

  routes do
    route(:durable_probe, start: :keeper)
  end
end

defmodule Lagrange.Engine.Test.FactPipeline do
  @moduledoc """
  A pipeline declaring one product fact, `:memo`, and no `:shape`
  (`agents/FR-540`). Registered in `config/test.exs` only.
  """
  use Lagrange.Engine.Pipeline.Dsl

  alias Lagrange.Engine.Test.ArtifactHooks

  pipeline_name(:fact_probe)

  roles do
    role(:noter,
      label: "Noting",
      description: "Holds the run open while the fact probe records its facts.",
      not_implemented: "a probe: tests drive its stages"
    )
  end

  artifacts do
    artifact :memo do
      label("Memo")
      stored(:inline)
      extract({ArtifactHooks, :plan})
    end
  end

  pipeline do
    stage(:noter, next: :complete)
  end

  routes do
    route(:fact_probe, start: :noter)
  end
end
