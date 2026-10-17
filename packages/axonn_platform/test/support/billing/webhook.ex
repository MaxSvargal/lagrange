defmodule Axonn.Billing.Webhook do
  @moduledoc """
  A billing webhook delivered as the route delivers it: `Axonn.Webhooks.Inbound.receive/3`,
  then the receipt's handler, so its provider events are stored on return
  (`webhooks/FR-004`).
  """

  @spec deliver(String.t(), binary(), [{String.t(), String.t()}]) ::
          {:ok, :accepted | :duplicate} | {:error, term()}
  def deliver(source, body, headers) do
    result = Axonn.Webhooks.Inbound.receive(source, body, headers)
    Axonn.Resource.Effects.Testing.run_effects()
    result
  end
end
