defmodule LagrangeAdminWeb.WidenedRun do
  @moduledoc """
  A run resource whose `state` constraint declares one value more than
  `Lagrange.Outbox.Run`'s (`admin-console/FR-057`). It lives here, not in the
  test file, so it compiles before protocols are consolidated: a resource
  defined in a test derives `Inspect` too late, which warns.
  """
  use Ash.Resource, domain: nil, validate_domain_inclusion?: false

  attributes do
    uuid_primary_key(:id)

    attribute(:state, :atom,
      public?: true,
      constraints: [one_of: [:pending, :retrying, :done, :discarded, :paused]]
    )
  end
end
