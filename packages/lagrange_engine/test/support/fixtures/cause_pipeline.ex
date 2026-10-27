defmodule Lagrange.Engine.Test.CausePipeline do
  @moduledoc """
  A pipeline that only declares a terminal cause, listed in the package's own
  `:pipelines` so a check elsewhere may refuse with a registered pipeline's
  cause (`agents/FR-392`). No host registers it.
  """
  use Lagrange.Engine.Pipeline.Dsl

  pipeline_name(:cause_probe)

  causes do
    cause(:probe_unsigned,
      label: "The probe was never signed",
      description: "A cause only the package's tests register, to be refused with."
    )
  end
end
