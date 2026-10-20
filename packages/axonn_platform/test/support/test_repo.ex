defmodule Axonn.Platform.TestRepo do
  @moduledoc "The repo the package's tests run on, over the shared test database (`platform/FR-008`)."
  use Axonn.Platform.Repo, otp_app: :axonn_platform
end
