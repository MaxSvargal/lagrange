defmodule Lagrange.ModelAccess.Media.Filter do
  @moduledoc """
  Which media provider may take a request (`model-access/FR-057`). A release
  names one module in `config :lagrange_model_access,
  Lagrange.ModelAccess.Media, filter: MyProduct.MediaFilter`; the gateway asks
  it before it estimates, reserves or sends anything, and takes the first
  provider of the route it allows.

  `facts` holds `:tenant_id`, `:modality`, `:operation` and `:data_class`, the
  class the caller states on `Media.request/3`. At boot and when tools are
  listed only `:modality` is set. The callback answers from memory: it runs
  before every request. A raise counts as a refusal.
  """
  @moduledoc tier: :public

  @type facts :: %{
          tenant_id: Ash.UUID.t() | nil,
          modality: atom() | nil,
          operation: atom() | nil,
          data_class: term()
        }

  @callback permit?(provider_id :: String.t(), facts()) :: boolean()
end
