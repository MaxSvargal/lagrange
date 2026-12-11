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
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "each line names the row's serve name, serve.name or else the row's name",
         %{tmp_dir: tmp} do
      rows = [
        %{"name" => "shop", "serve" => %{}},
        %{"name" => "lagrange", "serve" => %{"name" => "lagrange-console"}}
      ]

      text =
        render("lagrange-serve.sudoers.j2", Path.join(tmp, "sudoers"), %{
          "lagrange_loop_owner" => %{"name" => "dev1"},
          "lagrange_serve_rows" => rows
        })

      assert text =~ ~r{^dev1 ALL=\(root\) NOPASSWD: /usr/local/sbin/lagrange-serve shop \*$}m

      assert text =~
               ~r{^dev1 ALL=\(root\) NOPASSWD: /usr/local/sbin/lagrange-serve lagrange-console \*$}m

      refute text =~ "lagrange-serve lagrange *"
    end
  end

  describe "deployment/FR-404/S5" do
    @describetag scenario: "deployment/FR-404/S5"
    @describetag subject: "deployment/FR-404/S5"

    @token String.duplicate("a1", 32)
    @render Path.join(LagrangeHost.priv(), "bin/render.sh")

    defp render(template, dest, vars) do
      {out, status} =
        System.cmd(
          @render,
          [
            Path.join(@loop_host, "templates/#{template}"),
            dest,
            "@" <> Path.join(@loop_host, "defaults/main.yml"),
            JSON.encode!(vars)
          ],
          env: [{"LAGRANGE_PRODUCT", nil}],
          stderr_to_stdout: true
        )

      assert status == 0, out
      File.read!(dest)
    end

    defp link(etc, argv, sudo_user \\ nil) do
      System.cmd(@script, argv,
        env: [{"LAGRANGE_SERVE_ETC", etc}, {"SUDO_USER", sudo_user}],
        stderr_to_stdout: true
      )
    end

    test "root prints the row's entry link from the role's serve.conf and nothing else",
         %{tmp_dir: tmp} do
      etc = Path.join(tmp, "etc")
      File.mkdir_p!(Path.join(etc, "shop"))

      serve = %{
        "domain" => "shop.example.test",
        "port" => 4950,
        "release" => "shop",
        "migrate" => "Shop.Release.migrate()"
      }

      render("serve.conf.j2", Path.join(etc, "shop/serve.conf"), %{
        "lagrange_serve" => serve,
        "lagrange_serve_name" => "shop",
        "lagrange_serve_user" => "shop-stage",
        "lagrange_serve_root" => "/opt/shop",
        "lagrange_serve_secrets" => Path.join(etc, "shop"),
        "lagrange_serve_unit" => "shop-serve.service"
      })

      assert {out, 2} = link(etc, ["--link", "shop"])
      assert out =~ "shop" and out =~ "converge"

      File.write!(Path.join(etc, "shop/enter_link"), @token)

      assert link(etc, ["--link", "shop"]) ==
               {"https://shop.example.test/_lagrange/enter/#{@token}\n", 0}

      assert {out, 2} = link(etc, ["--link", "nope"])
      assert out =~ "nope"
      refute out =~ @token

      for argv <- [["--link"], ["--link", "../shop"], ["--link", "shop", "extra"]] do
        assert {out, 2} = link(etc, argv)
        refute out =~ @token
      end

      # The form the loop owner's sudoers entry allows reads `--link` as a release dir.
      assert {out, 2} = link(etc, ["shop", "--link"])
      refute out =~ @token
    end

    test "the loop owner's sudoers entry matches no --link invocation", %{tmp_dir: tmp} do
      rows = [%{"name" => "shop", "serve" => %{}}, %{"name" => "_x", "serve" => %{}}]

      lines =
        "lagrange-serve.sudoers.j2"
        |> render(Path.join(tmp, "sudoers"), %{
          "lagrange_loop_owner" => %{"name" => "dev1"},
          "lagrange_serve_rows" => rows
        })
        |> String.split("\n", trim: true)
        |> Enum.reject(&String.starts_with?(&1, "#"))

      assert lines == [
               "dev1 ALL=(root) NOPASSWD: /usr/local/sbin/lagrange-serve shop *",
               "dev1 ALL=(root) NOPASSWD: /usr/local/sbin/lagrange-serve _x *"
             ]

      # sudoers compares the first argument literally, and no row name may start with `-`.
      for line <- lines do
        [_, args] = String.split(line, "/usr/local/sbin/lagrange-serve ")
        [first, "*"] = String.split(args, " ")
        refute String.starts_with?(first, "-")
      end

      serve = %{
        "domain" => "shop.example.test",
        "port" => 4950,
        "release" => "shop",
        "migrate" => "Shop.Release.migrate()",
        "user" => "link-stage"
      }

      for name <- ["--link", "-x", "Shop"] do
        assert {:error, message} =
                 LagrangeHost.LoopRows.check(
                   %{"name" => "dev1"},
                   nil,
                   [%{"name" => name, "branch" => "main", "serve" => serve}],
                   [%{"name" => "dev1"}],
                   "loop.yml"
                 )

        assert message =~ name and message =~ "row name", message
      end
    end
  end

  describe "deployment/FR-2626/S2" do
    @describetag scenario: "deployment/FR-2626/S2"

    test "an install clears the start limit of the unit before each restart", %{tmp_dir: tmp} do
      host = host(tmp)
      assert {_out, 0} = serve(host, release(host, "r1", true))

      assert [
               "systemctl reset-failed shop-serve.service on releases/000001-" <> _,
               "systemctl restart shop-serve.service on releases/000001-" <> _
             ] =
               host.log
               |> File.read!()
               |> String.split("\n", trim: true)
               |> Enum.filter(&(&1 =~ "systemctl"))
    end
  end
end
