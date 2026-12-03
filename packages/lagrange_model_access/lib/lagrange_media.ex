defmodule LagrangeMedia do
  use Boundary, check: [in: false, out: false]

  @moduledoc """
  Media generation providers behind one behaviour (`model-access/FR-045`):
  `LagrangeMedia.Provider`, `LagrangeMedia.Cost`, `LagrangeMedia.Providers.Gemini`,
  `LagrangeMedia.Providers.OpenAI` and `LagrangeMedia.Providers.Fake`. Depends on
  no product module.
  """
  @moduledoc tier: :internal
end
