defmodule Lagrange.Integrations.Receipt do
  @moduledoc """
  A provider's answer to a delivery: its own id for the message, the
  message's status, and the parts it was billed as (an SMS's segments).
  """
  @moduledoc tier: :public

  defstruct [:external_id, status: :accepted, parts: 1]

  @type status :: :accepted | :delivered | :failed
  @type t :: %__MODULE__{external_id: String.t() | nil, status: status(), parts: pos_integer()}
end
