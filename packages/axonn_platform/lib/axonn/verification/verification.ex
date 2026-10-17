defmodule Axonn.Verification do
  @moduledoc """
  Violations of declared checks recorded in production (`verification/FR-005`).
  Operators read them; no tenant does.
  """
  use Ash.Domain, otp_app: :axonn

  resources do
    resource Axonn.Verification.Violation do
      define(:record_violation, action: :record)
      define(:list_violations, action: :read)
    end
  end
end
