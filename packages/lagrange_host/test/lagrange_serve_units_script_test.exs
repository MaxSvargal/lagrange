defmodule LagrangeHost.LagrangeServeUnitsScriptTest do
  # protects: deployment/FR-2628 a converge retires the serve unit of a row that no
  # longer serves, with no serving row too, and leaves a foreign unit and the row's data.
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @loop_host Path.join(LagrangeHost.package_roles(), "loop_host")
  @script Path.join(@loop_host, "files/lagrange-serve-units")
  @header "# Written by the loop_host role (deployment/FR-345, deployment/FR-2626); a hand edit is restored.\n"

  defp units(tmp, files) do
    dir = Path.join(tmp, "system")
    File.mkdir_p!(dir)
    for {name, text} <- files, do: File.write!(Path.join(dir, name), text)
    dir
  end

  defp run(tmp, dir, keep, env \\ []) do
    stub = Path.join(tmp, "systemctl")
    File.write!(stub, "#!/bin/sh\necho \"$*\" >> \"$STUB_LOG\"\n")
    File.chmod!(stub, 0o755)
    log = Path.join(tmp, "log")

    {out, status} =
      System.cmd(@script, [dir | keep],
        env: [{"LAGRANGE_SYSTEMCTL", stub}, {"STUB_LOG", log} | env],
        stderr_to_stdout: true
      )

    {out, status, if(File.exists?(log), do: File.read!(log), else: "")}
  end

  describe "deployment/FR-2628/S1" do
    @describetag scenario: "deployment/FR-2628/S1"
    @describetag subject: "deployment/FR-2628/S1"

    test "a dropped row's unit is stopped, disabled, cleared and removed; a foreign one stays",
         %{tmp_dir: tmp} do
      dir =
        units(tmp, [
          {"lagrange-console-serve.service", @header <> "[Unit]\n"},
          {"mine-serve.service", "[Unit]\nDescription=hand made\n"},
          {"lagrange-serve.slice", @header}
        ])

      assert {out, 0, log} = run(tmp, dir, [])

      assert String.split(out, "\n", trim: true) |> Enum.sort() ==
               [
                 "kept-foreign #{dir}/mine-serve.service",
                 "retired #{dir}/lagrange-console-serve.service"
               ]

      assert String.split(log, "\n", trim: true) == [
               "disable --now lagrange-console-serve.service",
               "reset-failed lagrange-console-serve.service",
               "daemon-reload"
             ]

      refute File.exists?(Path.join(dir, "lagrange-console-serve.service"))
      assert File.exists?(Path.join(dir, "mine-serve.service"))
      assert File.exists?(Path.join(dir, "lagrange-serve.slice"))
    end

    test "a dry run names what it would retire and changes nothing", %{tmp_dir: tmp} do
      dir = units(tmp, [{"shop-serve.service", @header}])
      assert {out, 0, ""} = run(tmp, dir, [], [{"LAGRANGE_SERVE_UNITS_DRY", "1"}])
      assert out == "retired #{dir}/shop-serve.service\n"
      assert File.exists?(Path.join(dir, "shop-serve.service"))
    end

    test "the role runs the retirement outside the serving rows' condition, keeping their names" do
      main = YamlElixir.read_from_file!(Path.join(@loop_host, "tasks/main.yml"))
      task = Enum.find(main, &(&1["name"] =~ "no longer serves loses its unit"))

      assert task["ansible.builtin.script"]["cmd"] ==
               "lagrange-serve-units {{ lagrange_serve_units }} {{ lagrange_serve_names | join(' ') }}"

      refute Map.has_key?(task, "when")
      refute Map.has_key?(task, "tags")
    end
  end

  describe "deployment/FR-2628/S2" do
    @describetag scenario: "deployment/FR-2628/S2"
    @describetag subject: "deployment/FR-2628/S2"

    test "a current row's unit is not touched", %{tmp_dir: tmp} do
      dir = units(tmp, [{"shop-serve.service", @header}])
      assert {"", 0, ""} = run(tmp, dir, ["shop"])
      assert File.exists?(Path.join(dir, "shop-serve.service"))
    end

    test "a missing unit directory is left alone", %{tmp_dir: tmp} do
      assert {"", 0, ""} = run(tmp, Path.join(tmp, "absent"), [])
    end
  end
end
