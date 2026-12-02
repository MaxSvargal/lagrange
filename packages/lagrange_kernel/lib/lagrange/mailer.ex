defmodule Lagrange.Mailer do
  use Lagrange.Boundary, deps: [Lagrange.Json]
  @moduledoc "The platform's Swoosh mailer."
  @moduledoc tier: :public
  use Swoosh.Mailer, otp_app: :lagrange_kernel
end
