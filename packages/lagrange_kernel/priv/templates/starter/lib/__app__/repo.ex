defmodule MyApp.Repo do
  @moduledoc "MyApp's repository."
  use Lagrange.Platform.Repo, otp_app: :my_app
end
