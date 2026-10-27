defmodule Axonn.Mailer do
  use Boundary, check: [in: false, out: false]
  @moduledoc "The platform's Swoosh mailer."
  use Swoosh.Mailer, otp_app: :axonn_platform
end
