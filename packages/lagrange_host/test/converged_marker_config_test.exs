defmodule LagrangeHost.ConvergedMarkerConfigTest do
  @moduledoc """
  The converged marker a local play refuses to run beside is the
  `:converged_marker` of the `:lagrange_host` env, `/etc/lagrange/host-converged`
  when unset (`deployment/FR-304`).
  """
  # guards: LagrangeHost.Config.converged_marker/0
  # Sync: app_env -- the cases set and delete a key of the :lagrange_host application env.
  use ExUnit.Case, async: false

  alias LagrangeHost.Config

  setup do
    before = Application.fetch_env(:lagrange_host, :converged_marker)

    on_exit(fn ->
      case before do
        {:ok, path} -> Application.put_env(:lagrange_host, :converged_marker, path)
        :error -> Application.delete_env(:lagrange_host, :converged_marker)
      end
    end)
  end

  test "the configured marker is the one read" do
    Application.put_env(:lagrange_host, :converged_marker, "/tmp/marker")
    assert Config.converged_marker() == "/tmp/marker"
  end

  test "an unset marker is /etc/lagrange/host-converged" do
    Application.delete_env(:lagrange_host, :converged_marker)
    assert Config.converged_marker() == "/etc/lagrange/host-converged"
  end
end
