defmodule LagrangeConsole.Repo do
  @moduledoc "The console's repository: the platform database it reads."
  use Lagrange.Platform.Repo, otp_app: :lagrange_console
end
