defmodule Axonn.Verification do
  @moduledoc """
  Violations of declared checks recorded in production (`verification/FR-005`).
  Operators read them; no tenant does.
  """
  use Axonn.Domain,
    ash: [otp_app: :axonn_platform],
    boundary: [check: [in: false, out: false]]

  resources do
    resource Axonn.Verification.Violation do
      define(:record_violation, action: :record)
      define(:list_violations, action: :read)
    end
  end
end
