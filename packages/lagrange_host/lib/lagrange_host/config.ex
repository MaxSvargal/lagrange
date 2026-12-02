defmodule LagrangeHost.Config do
  @moduledoc """
  The `:lagrange_host` application env. `:converged_marker` is the file the
  loop_host role writes on a host it converges, which `LagrangeHost.LocalPlay`
  refuses to run on (`deployment/FR-304`). Compiled for the package's own
  `:test`, a value a test set with the test kit's `with_config/2` is read
  first.
  """

  @converged_marker "/etc/lagrange/host-converged"

  if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Config) do
    @spec converged_marker() :: Path.t()
    def converged_marker,
      do: LagrangeTestKit.Config.get_env(:lagrange_host, :converged_marker, @converged_marker)
  else
    @spec converged_marker() :: Path.t()
    def converged_marker,
      do:
        Keyword.get(
          Application.get_all_env(:lagrange_host),
          :converged_marker,
          @converged_marker
        )
  end
end
