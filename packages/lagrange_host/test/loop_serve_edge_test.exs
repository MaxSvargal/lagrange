defmodule LagrangeHost.LoopServeEdgeTest do
  @moduledoc "`deployment/FR-398` to `deployment/FR-401`: the serving edge shares a host, it does not own it."
  use ExUnit.Case, async: true

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @loop_host Path.join(LagrangeHost.package_roles(), "loop_host")

  defp template(name), do: Path.join(@loop_host, "templates/#{name}")

  defp render(template, dir, vars) do
    dest = Path.join(dir, Path.basename(template, ".j2"))

    {out, status} =
      System.cmd(
        @render,
        [template, dest, "@" <> Path.join(@loop_host, "defaults/main.yml"), JSON.encode!(vars)],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  describe "deployment/FR-398/S1" do
    @describetag scenario: "deployment/FR-398/S1"
    @describetag subject: "deployment/FR-398/S1"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "an unset variable renders today's Caddyfile", %{tmp_dir: dir} do
      expected =
        "# Written by the loop_host role (deployment/FR-345); a hand edit is restored.\n" <>
          "import /etc/caddy/serve/*.caddy\n"

      assert render(template("serve-Caddyfile.j2"), dir, %{}) == expected

      assert render(template("serve-Caddyfile.j2"), dir, %{"lagrange_serve_caddy_global" => %{}}) ==
               expected
    end

    test "the default of the variable is an empty map" do
      defaults = YamlElixir.read_from_file!(Path.join(@loop_host, "defaults/main.yml"))
      assert defaults["lagrange_serve_caddy_global"] == %{}
    end
  end

  describe "deployment/FR-398/S2" do
    @describetag scenario: "deployment/FR-398/S2"
    @describetag subject: "deployment/FR-398/S2"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "the keys render as global options before the import", %{tmp_dir: dir} do
      global = %{
        "https_port" => 8443,
        "auto_https" => "disable_redirects",
        "default_sni" => "edge.example.test",
        "protocols" => ["h1", "h2"]
      }

      text =
        render(template("serve-Caddyfile.j2"), dir, %{"lagrange_serve_caddy_global" => global})

      assert text ==
               "# Written by the loop_host role (deployment/FR-345); a hand edit is restored.\n" <>
                 "{\n\thttps_port 8443\n\tauto_https disable_redirects\n" <>
                 "\tdefault_sni edge.example.test\n\tservers {\n\t\tprotocols h1 h2\n\t}\n}\n" <>
                 "import /etc/caddy/serve/*.caddy\n"
    end

    test "a key that is not set renders no line", %{tmp_dir: dir} do
      text =
        render(template("serve-Caddyfile.j2"), dir, %{
          "lagrange_serve_caddy_global" => %{"http_port" => 8080}
        })

      assert text =~ "{\n\thttp_port 8080\n}\nimport "
      refute text =~ "https_port"
      refute text =~ "servers"
    end
  end

  describe "deployment/FR-398/S3" do
    @describetag scenario: "deployment/FR-398/S3"
    @describetag subject: "deployment/FR-398/S3"

    test "an unknown key or a bad value is refused naming the key" do
      for {global, key} <- [
            {%{"admin" => "off"}, "admin"},
            {%{"https_port" => 70_000}, "https_port"},
            {%{"https_port" => "8443"}, "https_port"},
            {%{"http_port" => 0}, "http_port"},
            {%{"https_port" => 8443, "http_port" => 8443}, "http_port"},
            {%{"auto_https" => "on"}, "auto_https"},
            {%{"default_sni" => "bad host\n}"}, "default_sni"},
            {%{"protocols" => []}, "protocols"},
            {%{"protocols" => ["h4"]}, "protocols"},
            {%{"protocols" => "h1"}, "protocols"}
          ] do
        assert {:error, message} = LagrangeHost.ServeEdge.check_global(global)
        assert message =~ key, message
      end
    end

    test "a variable that is not a map is refused" do
      assert {:error, message} = LagrangeHost.ServeEdge.check_global(["https_port"])
      assert message =~ "lagrange_serve_caddy_global"
    end

    test "unset, empty and valid declarations pass" do
      assert :ok = LagrangeHost.ServeEdge.check_global(nil)
      assert :ok = LagrangeHost.ServeEdge.check_global(%{})

      assert :ok =
               LagrangeHost.ServeEdge.check_global(%{
                 "https_port" => 8443,
                 "http_port" => 8080,
                 "auto_https" => "disable_redirects",
                 "default_sni" => "edge.example.test",
                 "protocols" => ["h1", "h2", "h3"]
               })
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "the declaration is refused before any command when the inventory sets a bad key",
         %{tmp_dir: root} do
      File.cp_r!(Path.join(__DIR__, "fixtures/loop_host"), root)

      File.write!(Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml"), """
      lagrange_loop_owner: {name: dev1}
      lagrange_serve_caddy_global: {admin: "off"}
      """)

      error = assert_raise ArgumentError, fn -> LagrangeHost.load(root) end
      assert error.message =~ "lagrange_serve_caddy_global" and error.message =~ "admin"
    end
  end

  defp tasks(file), do: YamlElixir.read_from_file!(Path.join(@loop_host, "tasks/#{file}"))

  defp index(tasks, name), do: Enum.find_index(tasks, &(&1["name"] =~ name))

  describe "deployment/FR-399/S3" do
    @describetag scenario: "deployment/FR-399/S3"
    @describetag subject: "deployment/FR-399/S3"

    test "the port check runs before the Caddyfile is written" do
      serve = tasks("serve.yml")
      check = index(serve, "holds a port")
      caddyfile = index(serve, "The Caddyfile, which imports")

      assert is_integer(check) and is_integer(caddyfile)
      assert check < caddyfile
      assert check < index(serve, "Caddy loads a changed configuration")
      assert check < index(serve, "Caddy at the pinned version")

      task = Enum.at(serve, check)
      assert task["check_mode"] == false
      assert task["ansible.builtin.script"]["cmd"] =~ "lagrange-serve-ports"

      assert task["ansible.builtin.script"]["cmd"] =~
               "lagrange_serve_caddy_global.https_port | default(443)"

      assert task["ansible.builtin.script"]["cmd"] =~
               "lagrange_serve_caddy_global.http_port | default(80)"
    end

    test "the Caddyfile task validates the text before it replaces the file" do
      serve = tasks("serve.yml")
      task = Enum.at(serve, index(serve, "The Caddyfile, which imports"))

      assert task["ansible.builtin.template"]["validate"] ==
               "caddy validate --adapter caddyfile --config %s"
    end
  end

  describe "deployment/FR-400 wiring" do
    @describetag scenario: "deployment/FR-400/S1"
    @describetag subject: "deployment/FR-400/S1"

    test "pruning runs the script with the rows' names and no task deletes by find" do
      serve = tasks("serve.yml")
      prune = Enum.at(serve, index(serve, "loses its site"))

      assert prune["ansible.builtin.script"]["cmd"] =~
               "lagrange-serve-sites {{ lagrange_serve_sites }}"

      assert prune["ansible.builtin.script"]["cmd"] =~
               "lagrange_serve_rows | map(attribute='name')"

      assert prune["check_mode"] == false
      assert prune["environment"]["LAGRANGE_SERVE_SITES_DRY"] =~ "ansible_check_mode"
      assert prune["register"] == "lagrange_serve_site_pruned"

      refute Enum.any?(serve, &Map.has_key?(&1, "ansible.builtin.find"))
      refute Enum.any?(serve, &(&1["ansible.builtin.file"]["state"] == "absent"))
    end

    test "a foreign file is named in the converge output and does not fail it" do
      serve = tasks("serve.yml")
      warn = Enum.at(serve, index(serve, "foreign site"))

      assert warn["ansible.builtin.debug"]["msg"] =~ "kept-foreign"
      assert warn["when"] =~ "kept-foreign"
      refute Map.has_key?(warn, "ansible.builtin.fail")
    end
  end
end
