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
end
