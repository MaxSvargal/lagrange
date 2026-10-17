defmodule Axonn.Platform.TestSupport.Product do
  @moduledoc "The product the platform's tests serve (`platform/FR-035`)."
  use Axonn.Product

  identity do
    name("Axonn")
    theme(:axonn)
    currency(:usd)
    payments(Axonn.Billing.Providers.Stripe)
  end

  notifications do
    subject(:run_failed, sender: Axonn.Platform.TestSupport.Sender)
    subject(:environment_stopped, sender: Axonn.Platform.TestSupport.Sender)
  end

  guidance do
    kind(:brief)
    kind(:design_selection)
    kind(:page_collection)
    kind(:build)
    kind(:deploy)
  end

  meters do
    meter(:input_tokens, unit: :token)
    meter(:output_tokens, unit: :token)
    meter(:cached_input_tokens, unit: :token)
    meter(:cache_creation_tokens, unit: :token)
    meter(:reasoning_tokens, unit: :token)
    meter(:image_output_tokens, unit: :token)
    meter(:requests, unit: :request)
    meter(:embedding_tokens, unit: :token)
    meter(:reserved_memory, unit: :megabyte)
  end

  inbound do
    source(:stripe, verifier: Axonn.Billing.Providers.Stripe)
  end

  capabilities do
    capability(:app_hosting)
  end
end

defmodule Axonn.Platform.TestSupport.Sender do
  @moduledoc "The sender of the test product's notification subjects."
end
