defmodule Lagrange.Hosting.ReleaseBootTest do
  @moduledoc "`Lagrange.Hosting.Release.sandbox_boot/1` writes the sandbox boot file (`hosting/FR-009`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp loads({:apply, {:application, :load, [app]}}), do: [app]
  defp loads({:kernelProcess, _, {:application_controller, :start, [app]}}), do: [app]
  defp loads(_instruction), do: []

  defp release(dir) do
    Mix.ensure_application!(:sasl)
    config = Keyword.put(Mix.Project.config(), :releases, shop: [])
    release = Mix.Release.from_config!(:shop, config, path: dir, quiet: true)
    beside_otp = [path: :filename.join(:code.lib_dir(), ~c"beside_otp-0.1.0"), otp_app?: false]
    File.mkdir_p!(Path.join(dir, "bin"))
    %{release | applications: Map.put(release.applications, :beside_otp, beside_otp)}
  end

  @tag subject: "hosting/FR-009/S1"
  test "the boot file starts the two base applications", %{tmp_dir: dir} do
    release = release(dir)

    assert %Mix.Release{} = Lagrange.Hosting.Release.sandbox_boot(release)

    {:script, _id, instructions} =
      dir |> Path.join("bin/start.boot") |> File.read!() |> :erlang.binary_to_term()

    loaded =
      for instruction <- instructions, {:application, app, _} <- loads(instruction), do: app

    started = for {:apply, {:application, :start_boot, [app | _]}} <- instructions, do: app
    assert Enum.sort(loaded) == [:kernel, :stdlib]
    assert Enum.sort(started) == [:kernel, :stdlib]

    paths = for {:path, paths} <- instructions, path <- paths, do: to_string(path)
    assert paths != []
    assert Enum.all?(paths, &String.starts_with?(&1, "$ROOT/lib/")), inspect(paths)

    refute File.exists?(Path.join(dir, "bin/start.script"))
    refute File.exists?(Path.join(dir, "bin/start.rel"))
  end
end
