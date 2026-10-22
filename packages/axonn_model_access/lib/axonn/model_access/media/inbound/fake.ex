defmodule Axonn.ModelAccess.Media.Inbound.Fake do
  @moduledoc "The fake media provider's webhooks, the inbound source `media_fake` (`model-access/FR-047`)."
  use Axonn.ModelAccess.Media.Inbound, provider: AxonnMedia.Providers.Fake
end
