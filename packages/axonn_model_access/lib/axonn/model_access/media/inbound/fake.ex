defmodule Axonn.ModelAccess.Media.Inbound.Fake do
  @moduledoc "The fake media provider's webhooks, the inbound source `media_fake` (`model-access/FR-047`)."
  @moduledoc tier: :internal
  use Axonn.ModelAccess.Media.Inbound, provider: AxonnMedia.Providers.Fake
end
