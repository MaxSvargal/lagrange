defmodule LagrangeHost.LagrangeServeScriptTest do
  @moduledoc "`deployment/FR-346`: `lagrange-serve ROW DIR` installs a staging release or keeps the last one."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @loop_host Path.join(LagrangeHost.package_roles(), "loop_host")
  @script Path.join(@loop_host, "files/lagrange-serve")

  defp host(tmp) do
    root = Path.join(tmp, "opt/shop")
    etc = Path.join(tmp, "etc")
    File.mkdir_p!(Path.join(root, "releases"))
    File.mkdir_p!(Path.join(etc, "shop"))

    File.write!(Path.join(etc, "shop/serve.conf"), """
    SERVE_USER=shop-stage
    SERVE_RELEASE=shop
    SERVE_PORT=4950
    SERVE_MIGRATE='Shop.Release.migrate()'
    SERVE_ROOT=#{root}
    SERVE_ENV=/etc/shop/serve.env
    SERVE_MIGRATE_ENV=#{etc}/shop/migrate.env
    SERVE_UNIT=shop-serve.service
    """)

    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)

    stubs = %{
      "chown" => ~S"""
      printf 'chown %s\n' "$*" >> "$STUB_LOG"
      """,
      "systemd-run" => ~S"""
      printf 'systemd-run %s\n' "${@: -1}" >> "$STUB_LOG"
      """,
      "systemctl" => ~S"""
      printf 'systemctl %s %s on %s\n' "$1" "$2" "$(readlink "$SERVE_ROOT_T/current")" >> "$STUB_LOG"
      """,
      "curl" => ~S"""
      [ -e "$SERVE_ROOT_T/current/answers" ] && printf 200 || printf 000
      """
    }

    for {name, body} <- stubs do
      File.write!(Path.join(bin, name), "#!/usr/bin/env bash\n#{body}\n")
      File.chmod!(Path.join(bin, name), 0o755)
    end

    %{tmp: tmp, root: root, etc: etc, bin: bin, log: Path.join(tmp, "calls.log")}
  end

  defp release(host, name, answers?) do
    dir = Path.join(host.tmp, "build/#{name}")
    File.mkdir_p!(Path.join(dir, "bin"))
    File.write!(Path.join(dir, "bin/shop"), "#!/bin/sh\n")
    File.chmod!(Path.join(dir, "bin/shop"), 0o755)
    File.write!(Path.join(dir, "VERSION"), name)
    if answers?, do: File.touch!(Path.join(dir, "answers"))
    dir
  end

  defp serve(host, dir) do
    System.cmd(@script, ["shop", dir],
      env: [
        {"PATH", host.bin <> ":" <> System.get_env("PATH")},
        {"STUB_LOG", host.log},
        {"SERVE_ROOT_T", host.root},
        {"LAGRANGE_SERVE_ETC", host.etc},
        {"LAGRANGE_SERVE_PROBE_SECONDS", "2"},
        {"SUDO_USER", nil}
      ],
      stderr_to_stdout: true
    )
  end

  defp current(host), do: File.read!(Path.join(host.root, "current/VERSION"))

  describe "deployment/FR-346/S1" do
    @describetag scenario: "deployment/FR-346/S1"
    @describetag subject: "deployment/FR-346/S1"

    test "a release that answers becomes current after its migrate and restart", %{tmp_dir: tmp} do
      host = host(tmp)
      assert {_out, 0} = serve(host, release(host, "r1", true))
      assert {out, 0} = serve(host, release(host, "r2", true))

      assert current(host) == "r2"
      assert out =~ "shop serves 000002-"

      calls = File.read!(host.log)
      assert calls =~ "systemd-run Shop.Release.migrate()"
      assert calls =~ ~r/^chown -R root:root .*000002-.*\.new$/m
      assert calls =~ ~r{^systemctl restart shop-serve.service on releases/000002-}m
    end

    test "only the three newest releases are kept", %{tmp_dir: tmp} do
      host = host(tmp)
      for n <- 1..5, do: assert({_, 0} = serve(host, release(host, "r#{n}", true)))

      assert host.root
             |> Path.join("releases")
             |> File.ls!()
             |> Enum.sort()
             |> Enum.map(&binary_part(&1, 0, 6)) ==
               ~w(000003 000004 000005)

      assert current(host) == "r5"
    end

    test "a dir without the release's bin, or a row that serves nothing, is refused", %{
      tmp_dir: tmp
    } do
      host = host(tmp)
      assert {out, 2} = serve(host, Path.join(tmp, "nothing"))
      assert out =~ "bin/shop"

      assert {out, 2} =
               System.cmd(@script, ["other", tmp],
                 env: [{"LAGRANGE_SERVE_ETC", host.etc}, {"SUDO_USER", nil}],
                 stderr_to_stdout: true
               )

      assert out =~ "other"
    end
  end

  describe "deployment/FR-346/S2" do
    @describetag scenario: "deployment/FR-346/S2"
    @describetag subject: "deployment/FR-346/S2"

    test "a release that never answers puts current back on the last one and exits 1",
         %{tmp_dir: tmp} do
      host = host(tmp)
      assert {_out, 0} = serve(host, release(host, "r1", true))
      assert {out, 1} = serve(host, release(host, "r2", false))

      assert out =~ "did not answer on port 4950"
      assert current(host) == "r1"

      last_restart =
        host.log
        |> File.read!()
        |> String.split("\n", trim: true)
        |> Enum.filter(&(&1 =~ "restart"))
        |> List.last()

      assert last_restart =~ ~r{on releases/000001-}
    end

    test "under sudo the probe window and the config directory are the host's", %{tmp_dir: tmp} do
      host = host(tmp)

      {out, status} =
        System.cmd(@script, ["shop", release(host, "r1", true)],
          env: [{"LAGRANGE_SERVE_ETC", host.etc}, {"SUDO_USER", "dev1"}],
          stderr_to_stdout: true
        )

      assert status == 2
      assert out =~ "/etc/lagrange/serve/shop/serve.conf"
    end
  end

  describe "deployment/FR-346/S1 sudoers" do
    @describetag scenario: "deployment/FR-346/S1"
    @describetag subject: "deployment/FR-346/S1"

    test "the loop owner may run lagrange-serve for each serving row and nothing else" do
      task =
        @loop_host
        |> Path.join("tasks/serve.yml")
        |> YamlElixir.read_from_file!()
        |> Enum.find(&(&1["name"] =~ "runs lagrange-serve"))

      assert task["ansible.builtin.template"]["validate"] == "visudo -cf %s"
      assert task["ansible.builtin.template"]["mode"] == "0440"

      template = File.read!(Path.join(@loop_host, "templates/lagrange-serve.sudoers.j2"))

      assert template =~
               "{{ lagrange_loop_owner.name }} ALL=(root) NOPASSWD: {{ lagrange_serve_script }} {{ row.name }} *"

      assert template =~ "{% for row in lagrange_serve_rows %}"
    end
  end
end
