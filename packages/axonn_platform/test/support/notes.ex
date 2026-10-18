defmodule Axonn.Platform.TestSupport.Notes do
  @moduledoc """
  Test-only domain hosting `Axonn.Platform.TestSupport.TenantNote`.
  """
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Axonn.Platform.TestSupport.TenantNote do
      define(:create_note, action: :create, args: [:body])
      define(:list_notes, action: :read)
      define(:get_note, action: :read, get_by: [:id])
    end
  end
end
