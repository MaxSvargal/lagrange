defmodule Lagrange.Engine.Roles.Model.GuardTest do
  @moduledoc "The boot guard names the config key an operator sets."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Roles.Model.Guard

  defmodule Unrooted do
    @moduledoc false
    def run_path(_attribution), do: {:error, :storage_root_not_configured}
  end

  @tag subject: "Lagrange.Engine.Roles.Model.Guard"
  test "an unset storage root names the platform's storage config key" do
    Lagrange.Engine.Binding.bind(:workspace, Unrooted)

    error = assert_raise RuntimeError, fn -> Guard.verify!() end
    assert error.message =~ "config :lagrange_platform, Lagrange.Storage.Filesystem, root:"
    refute error.message =~ "AXONN_"
  end
end
