defmodule AxonnMedia do
  use Boundary, check: [in: false, out: false]
  @moduledoc """
  Media generation providers behind one behaviour (`model-access/FR-045`):
  `AxonnMedia.Provider`, `AxonnMedia.Cost`, `AxonnMedia.Providers.Gemini`
  and `AxonnMedia.Providers.Fake`. Depends on no Axonn module.
  """
  @moduledoc tier: :internal
end
