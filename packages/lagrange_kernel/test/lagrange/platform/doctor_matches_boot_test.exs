defmodule Lagrange.Platform.DoctorMatchesBootTest do
  @moduledoc "The doctor answers as the boot does for a key left to its default (`platform/FR-068`)."
  # Sync: node_global -- the doctor's `Declaration.load!/0` writes a persistent term
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.Application, as: PlatformApplication
  alias Lagrange.Product.Declaration

  defmodule Port do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys, do: [{:doctor_matches_boot_app, __MODULE__, [port: [default: :stub]]}]

    @impl Lagrange.Extension
    def boot_checks, do: [port: &port_check/0]

    defp port_check do
      case Application.get_env(:doctor_matches_boot_app, __MODULE__, [])[:port] do
        nil -> {:error, "port: is not set"}
        _port -> :ok
      end
    end
  end

  defmodule NoKey do
    use Lagrange.Product

    identity do
      name("No key")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Platform.DoctorMatchesBootTest.Port)
    end
  end

  @tag subject: "platform/FR-068/S2/doctor-adopts-what-the-boot-adopts"
  test "a product that leaves a key to its default passes the doctor and the boot" do
    on_exit(fn -> Declaration.load!() end)
    with_config(:lagrange_kernel, product: NoKey)

    assert [%{status: :ok}] =
             Enum.filter(PlatformApplication.diagnose(), &(&1.check =~ "Port"))

    assert Application.get_env(:doctor_matches_boot_app, Port)[:port] == :stub
    assert PlatformApplication.verify!() == :ok
  end
end
