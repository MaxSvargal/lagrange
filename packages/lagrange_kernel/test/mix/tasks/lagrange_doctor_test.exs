defmodule Mix.Tasks.Lagrange.DoctorTest do
  @moduledoc "`mix lagrange.doctor --env` runs the checks under the named Mix env (`platform/FR-073`)."
  # Sync: node_global -- it sets the node's Mix env to reach the rerun path.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Mix.Tasks.Lagrange.Doctor

  @tag subject: "Mix.Tasks.Lagrange.Doctor/env-reruns-under-named-env"
  test "--env names another env: the checks rerun under it with the other options kept" do
    previous = Mix.env()
    Mix.env(:dev)
    on_exit(fn -> Mix.env(previous) end)

    output =
      capture_io(fn ->
        try do
          Doctor.run(["--env", "test", "--skip", "queues"])
        catch
          :exit, {:shutdown, _status} -> :failed
        end
      end)

    lines = String.split(output, "\n", trim: true)
    assert "skip queues" in lines, output
    assert Enum.any?(lines, &String.starts_with?(&1, "ok identity_from")), output
  end

  @tag subject: "Mix.Tasks.Lagrange.Doctor/env-names-own-env-runs-in-place"
  test "--env names the running env: the checks run in place" do
    LagrangeTestKit.Shell.capture()

    try do
      Doctor.run(["--env", to_string(Mix.env()), "--skip", "queues"])
    catch
      :exit, {:shutdown, 1} -> :failed
    end

    assert_received {:mix_shell, :info, ["skip queues"]}
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "platform/FR-073/S4"
  @tag subject: "platform/FR-073/S4/doctor-fails-a-removed-module"
  test "a framework module nothing compiled defines fails the doctor, and --skip leaves it out",
       %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "lib"))

    File.write!(
      Path.join(root, "lib/shop.ex"),
      "defmodule Shop, do: def(kids, do: [Lagrange.Gone])\n"
    )

    LagrangeTestKit.Shell.capture()

    File.cd!(root, fn ->
      assert catch_exit(Doctor.run(["--skip", "queues"])) == {:shutdown, 1}
    end)

    assert_received {:mix_shell, :info,
                     ["fail named_modules lib/shop.ex:1 names Lagrange.Gone" <> _]}

    File.cd!(root, fn ->
      try do
        Doctor.run(["--skip", "queues", "--skip", "named_modules"])
      catch
        :exit, {:shutdown, 1} -> :failed
      end
    end)

    assert_received {:mix_shell, :info, ["skip named_modules"]}
    refute_received {:mix_shell, :info, ["fail named_modules" <> _]}
  end

  # The doctor answers as the boot does for a key left to its default (`platform/FR-068`),
  # moved here from doctor_matches_boot_test.exs to keep the serial module count at its target.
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
      extension(Mix.Tasks.Lagrange.DoctorTest.Port)
    end
  end

  @tag subject: "platform/FR-068/S2/doctor-adopts-what-the-boot-adopts"
  test "a product that leaves a key to its default passes the doctor and the boot" do
    on_exit(fn -> Lagrange.Product.Declaration.load!() end)
    LagrangeTestKit.Config.with_config(:lagrange_kernel, product: NoKey)

    assert [%{status: :ok}] =
             Enum.filter(Lagrange.Platform.Application.diagnose(), &(&1.check =~ "Port"))

    assert Application.get_env(:doctor_matches_boot_app, Port)[:port] == :stub
    assert Lagrange.Platform.Application.check_boot!() == :ok
  end
end
