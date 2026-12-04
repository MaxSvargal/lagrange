defmodule Lagrange.Platform.TestSupport.Notes do
  @moduledoc """
  Test-only domain hosting `Lagrange.Platform.TestSupport.TenantNote`,
  `Lagrange.Platform.TestSupport.TenantNoteMark`,
  `Lagrange.Platform.TestSupport.KeyedNote`,
  `Lagrange.Platform.TestSupport.TokenCounter` and
  `Lagrange.Platform.TestSupport.ProductOffboardedNote`.
  """
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Lagrange.Platform.TestSupport.TenantNote do
      define(:create_note, action: :create, args: [:body])
      define(:list_notes, action: :read)
      define(:get_note, action: :read, get_by: [:id])
    end

    resource(Lagrange.Platform.TestSupport.TenantNoteMark)
    resource(Lagrange.Platform.TestSupport.KeyedNote)
    resource(Lagrange.Platform.TestSupport.TokenCounter)
    resource(Lagrange.Platform.TestSupport.ProductOffboardedNote)
  end
end
