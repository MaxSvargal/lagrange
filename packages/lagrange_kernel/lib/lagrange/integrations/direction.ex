defmodule Lagrange.Integrations.Direction do
  @moduledoc """
  A kind of outside message (`platform/FR-295`): `:sms` and `:mail` are the
  platform's, a product declares its own. The adapter validates a message
  before a provider is asked to deliver it.
  """
  @moduledoc tier: :extension

  @callback validate(message :: map()) :: :ok | {:error, String.t()}
end
