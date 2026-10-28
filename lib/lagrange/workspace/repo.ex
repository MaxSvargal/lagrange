defmodule Lagrange.Workspace.Repo do
  @moduledoc "The repo `ash_codegen` checks the packages' snapshots and migrations against (`platform/FR-047`)."
  use Lagrange.Platform.Repo, otp_app: :lagrange_workspace
end
