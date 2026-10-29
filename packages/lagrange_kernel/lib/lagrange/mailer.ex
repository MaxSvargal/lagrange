defmodule Lagrange.Mailer do
  use Boundary, check: [in: false, out: false]
  @moduledoc "The platform's Swoosh mailer."
  use Swoosh.Mailer, otp_app: :lagrange_platform
end
