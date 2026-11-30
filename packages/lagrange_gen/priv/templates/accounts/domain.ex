defmodule MyApp.Accounts do
  @moduledoc "The people who sign in, their sessions and their organizations."

  use Boundary, top_level?: true, check: [in: false, out: false]
  use Ash.Domain, otp_app: :my_app

  resources do
    MY_APP_RESOURCES
  end
end
