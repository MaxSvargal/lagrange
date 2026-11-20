defmodule Lagrange.Integrations.Failure do
  @moduledoc """
  Why a provider call failed (`platform/FR-293`). `permanent?` means trying
  the same message again cannot help; `needs_person?` means a person must
  act, such as refused credentials, and pauses the connection at once;
  `retry_after` is the provider's hint in seconds.
  """
  @moduledoc tier: :public

  @enforce_keys [:reason]
  defstruct [:reason, :retry_after, permanent?: false, needs_person?: false]

  @type t :: %__MODULE__{
          reason: String.t(),
          retry_after: pos_integer() | nil,
          permanent?: boolean(),
          needs_person?: boolean()
        }
end
