defmodule Lagrange.Mailer do
  use Boundary, check: [in: false, out: false]
  @moduledoc "The platform's Swoosh mailer."
  @moduledoc tier: :public
  use Swoosh.Mailer, otp_app: :lagrange_kernel
end
