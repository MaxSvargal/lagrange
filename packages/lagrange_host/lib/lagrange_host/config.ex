defmodule LagrangeHost.Config do
  @moduledoc """
  The `:lagrange_host` application env. `:converged_marker` is the file the
  loop_host role writes on a host it converges, which `LagrangeHost.LocalPlay`
  refuses to run on (`deployment/FR-304`).
  """

  @converged_marker "/etc/lagrange/host-converged"

  @spec converged_marker() :: Path.t()
  def converged_marker,
    do: Keyword.get(Application.get_all_env(:lagrange_host), :converged_marker, @converged_marker)
end
