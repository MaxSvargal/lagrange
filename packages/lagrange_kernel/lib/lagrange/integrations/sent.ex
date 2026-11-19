defmodule Lagrange.Integrations.Sent do
  @moduledoc """
  A message a provider was asked to deliver, as `Lagrange.Integrations.Provider.lookup/2`
  receives it: its stable `reference`, and the provider's `external_id` and
  `accepted_at` when its answer arrived, `nil` when it was lost.
  """
  @moduledoc tier: :public

  @enforce_keys [:reference]
  defstruct [:reference, :external_id, :accepted_at]

  @type t :: %__MODULE__{
          reference: String.t(),
          external_id: String.t() | nil,
          accepted_at: DateTime.t() | nil
        }
end
