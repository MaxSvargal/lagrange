defmodule Lagrange.Platform.TestSupport.Notes do
  @moduledoc """
  Test-only domain hosting `Lagrange.Platform.TestSupport.TenantNote` and
  `Lagrange.Platform.TestSupport.TokenCounter`.
  """
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Lagrange.Platform.TestSupport.TenantNote do
      define(:create_note, action: :create, args: [:body])
      define(:list_notes, action: :read)
      define(:get_note, action: :read, get_by: [:id])
    end

    resource(Lagrange.Platform.TestSupport.TokenCounter)
  end
end
