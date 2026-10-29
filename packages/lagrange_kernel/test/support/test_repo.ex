defmodule Lagrange.Platform.TestRepo do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc "The repo the package's tests run on, over the shared test database (`platform/FR-008`)."
  use Lagrange.Platform.Repo, otp_app: :lagrange_platform
end
