defmodule Lagrange.Effects do
  @moduledoc """
  The outbox of declared side effects (`platform/FR-021`): one run per
  effect and key, the worker that attempts it, and the operator's retry and
  discard.
  """
  use Lagrange.Domain,
    ash: [otp_app: :lagrange_platform],
    boundary: [check: [in: false, out: false]]

  resources do
    resource Lagrange.Effects.Run do
      define(:list_runs, action: :read)
      define(:get_run, action: :read, get_by: [:id])
      define(:retry_run, action: :retry)
      define(:discard_run, action: :discard)
    end
  end
end
