defmodule LagrangeHost.LoopServeEdgeTest do
  @moduledoc "`deployment/FR-398` to `deployment/FR-401`: the serving edge shares a host, it does not own it."
  use ExUnit.Case, async: true

  alias LagrangeHost.ServeEdge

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

      # Each row's serve name, else its name (`lagrange_serve_names`).
      assert prune["ansible.builtin.script"]["cmd"] =~ "lagrange_serve_names"

      assert YamlElixir.read_from_file!(Path.join(@loop_host, "defaults/main.yml"))[
               "lagrange_serve_names"
             ] =~ "zip(lagrange_serve_rows | map(attribute='name'))"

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

  @static %{
    "name" => "landing",
    "domains" => ["a.example.test", "b.example.test"],
    "root" => "/srv/www/a",
    "encode" => ["zstd", "gzip"],
    "header_remove" => ["Server"]
  }

  describe "deployment/FR-401: one sign-in for several sites" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    @proxy %{
      "name" => "board",
      "domains" => ["board.example.test"],
      "port" => 4970,
      "prefix" => "/screens",
      "home" => "/_app/"
    }
    @serving [%{"name" => "shop", "serve" => %{"domain" => "shop.example.test"}}]
    @gate %{"row" => "shop", "check" => %{"port" => 4970, "path" => "/auth"}}

    test "a proxied row asks the sign-in check and passes its login on", %{tmp_dir: dir} do
      text =
        render(template("serve-gate.caddy.j2"), dir, %{
          "lagrange_serve_static" => @proxy,
          "lagrange_serve_gate" => @gate
        })

      assert text =~
               "forward_auth 127.0.0.1:4970 {\n\t\turi /auth\n\t\tcopy_headers X-Remote-User\n\t}"

      assert text =~ "redir / /_app/ 302"
      assert text =~ "rewrite * /screens{uri}"
      assert text =~ "header_up -Authorization"
      refute text =~ "basic_auth"
    end

    # forward_auth fails closed: an unreachable check answers 502 unless a handle_errors lets it on.
    test "the sign-in check stands before the proxy and nothing catches its failure", %{
      tmp_dir: dir
    } do
      text =
        render(template("serve-gate.caddy.j2"), dir, %{
          "lagrange_serve_static" => @proxy,
          "lagrange_serve_gate" => @gate
        })

      [before, _] = String.split(text, "reverse_proxy", parts: 2)
      assert before =~ "forward_auth"
      refute text =~ "handle_errors"
    end

    test "a proxied row without a gate, or a gate without a serving row or a check, is refused" do
      assert ServeEdge.check_gate(@gate, [@proxy], @serving) == :ok
      assert {:error, message} = ServeEdge.check_gate(nil, [@proxy], @serving)
      assert message =~ "needs lagrange_serve_gate"
      assert {:error, _} = ServeEdge.check_gate(%{@gate | "row" => "none"}, [@proxy], @serving)
      assert {:error, _} = ServeEdge.check_gate(Map.delete(@gate, "check"), [], @serving)
    end
  end

  describe "deployment/FR-401/S1" do
    @describetag scenario: "deployment/FR-401/S1"
    @describetag subject: "deployment/FR-401/S1"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "a static row renders a file server", %{tmp_dir: dir} do
      text = render(template("serve-static.caddy.j2"), dir, %{"lagrange_serve_static" => @static})

      assert text ==
               "# Written by the loop_host role (deployment/FR-401); a hand edit is restored.\n" <>
                 "a.example.test, b.example.test {\n\troot * /srv/www/a\n\tencode zstd gzip\n" <>
                 "\theader -Server\n\tfile_server\n}\n"

      refute text =~ "basic_auth"
    end

    test "a row with no encode and no removed header renders neither line", %{tmp_dir: dir} do
      row = Map.drop(@static, ["encode", "header_remove"])
      text = render(template("serve-static.caddy.j2"), dir, %{"lagrange_serve_static" => row})

      assert text =~ "root * /srv/www/a\n\tfile_server\n}\n"
      refute text =~ "encode" or text =~ "header"
    end

    test "the default is no static rows, and the loop writes each into the site directory" do
      defaults = YamlElixir.read_from_file!(Path.join(@loop_host, "defaults/main.yml"))
      assert defaults["lagrange_serve_static_sites"] == []

      serve = tasks("serve.yml")
      loop = Enum.at(serve, index(serve, "Each static site"))
      assert loop["ansible.builtin.include_tasks"]["file"] == "serve_static.yml"
      assert loop["loop"] == "{{ lagrange_serve_static_sites }}"

      main = tasks("main.yml")
      include = Enum.at(main, index(main, "its staging behind basic auth"))
      assert include["when"] =~ "lagrange_serve_static_sites | length > 0"
      assert include["when"] =~ "lagrange_serve_rows | length > 0"

      writes = tasks("serve_static.yml")
      template = Enum.at(writes, index(writes, "static site, served from"))

      assert template["ansible.builtin.template"]["src"] ==
               "{{ 'serve-gate.caddy.j2' if lagrange_serve_static.port is defined else 'serve-static.caddy.j2' }}"

      assert template["ansible.builtin.template"]["dest"] == "{{ lagrange_serve_static_file }}"
    end
  end

  describe "deployment/FR-401/S2" do
    @describetag scenario: "deployment/FR-401/S2"
    @describetag subject: "deployment/FR-401/S2"

    defp serving(domain, name \\ "shop"),
      do: [%{"name" => name, "serve" => %{"domain" => domain, "port" => 4950}}]

    test "a bad static row is refused naming the row and the key" do
      for {row, key} <- [
            {Map.put(@static, "root", "www"), "root"},
            {Map.put(@static, "root", "/srv/a b"), "root"},
            {Map.delete(@static, "root"), "root"},
            {Map.delete(@static, "name"), "name"},
            {Map.put(@static, "name", "Land Ing"), "name"},
            {Map.delete(@static, "domains"), "domains"},
            {Map.put(@static, "domains", []), "domains"},
            {Map.put(@static, "domains", ["a.example.test {"]), "domains"},
            {Map.put(@static, "encode", ["br"]), "encode"},
            {Map.put(@static, "encode", "gzip"), "encode"},
            {Map.put(@static, "header_remove", ["Bad Header"]), "header_remove"},
            {Map.put(@static, "adopt", "yes"), "adopt"},
            {Map.put(@static, "basic_auth", "x"), "basic_auth"}
          ] do
        assert {:error, message} = LagrangeHost.ServeEdge.check_static([row])
        assert message =~ "landing" or key == "name", message
        assert message =~ key, message
      end
    end

    test "a name or a domain a serving row or another static row uses is refused" do
      assert {:error, message} =
               LagrangeHost.ServeEdge.check_static(
                 [Map.put(@static, "name", "shop")],
                 serving("x.example.test")
               )

      assert message =~ "shop" and message =~ "name"

      assert {:error, message} =
               LagrangeHost.ServeEdge.check_static([@static], serving("b.example.test"))

      assert message =~ "landing" and message =~ "domains" and message =~ "b.example.test"

      other = %{@static | "name" => "second", "domains" => ["a.example.test"]}
      assert {:error, message} = LagrangeHost.ServeEdge.check_static([@static, other])
      assert message =~ "second" and message =~ "a.example.test"

      assert {:error, message} = LagrangeHost.ServeEdge.check_static([@static, @static])
      assert message =~ "landing" and message =~ "name"
    end

    test "unset, empty and valid rows pass" do
      assert :ok = LagrangeHost.ServeEdge.check_static(nil)
      assert :ok = LagrangeHost.ServeEdge.check_static([])
      assert :ok = LagrangeHost.ServeEdge.check_static([@static], serving("shop.example.test"))
      assert :ok = LagrangeHost.ServeEdge.check_static([Map.put(@static, "adopt", true)])
    end

    test "a domain-style static name is accepted and unsafe names are refused" do
      site = %{@static | "name" => "wedding-dresses-cheap.com"}
      assert :ok = LagrangeHost.ServeEdge.check_static([Map.put(site, "adopt", true)])
      assert :ok = LagrangeHost.ServeEdge.check_static([%{@static | "name" => "a.b.c-d"}])

      # the role writes NAME.caddy, so the adopted file is the hand-made one
      writes = tasks("serve_static.yml")

      set =
        Enum.find(writes, &get_in(&1, ["ansible.builtin.set_fact", "lagrange_serve_static_file"]))

      assert set["ansible.builtin.set_fact"]["lagrange_serve_static_file"] ==
               "{{ lagrange_serve_sites }}/{{ lagrange_serve_static.name }}.caddy"

      for bad <- [
            "../etc",
            "a/b",
            "a..b",
            "Wedding.com",
            ".hidden",
            "trailing.",
            "-lead",
            "a b",
            ""
          ] do
        assert {:error, message} =
                 LagrangeHost.ServeEdge.check_static([%{@static | "name" => bad}])

        assert message =~ "name", bad
      end
    end

    test "a serving row's name keeps the account-style rule" do
      assert {:error, _} =
               LagrangeHost.LoopRows.check(
                 %{"name" => "dev1"},
                 [],
                 [
                   %{
                     "name" => "shop.example.com",
                     "serve" => %{"domain" => "shop.example.com", "port" => 4950}
                   }
                 ],
                 [],
                 "inventory.yml"
               )
    end

    test "a list that is not rows is refused" do
      assert {:error, message} = LagrangeHost.ServeEdge.check_static(%{"name" => "x"})
      assert message =~ "lagrange_serve_static_sites"
      assert {:error, _} = LagrangeHost.ServeEdge.check_static(["landing"])
    end
  end

  describe "deployment/FR-401/S3" do
    @describetag scenario: "deployment/FR-401/S3"
    @describetag subject: "deployment/FR-401/S3"

    test "a hand-made file is adopted only on request" do
      writes = tasks("serve_static.yml")
      stat = index(writes, "target file")
      head = index(writes, "first line")
      refusal = index(writes, "hand-made file")
      copy = index(writes, "old text")
      write = index(writes, "static site, served from")

      assert Enum.all?([stat, head, refusal, copy, write], &is_integer/1)
      assert stat < head and head < refusal and refusal < copy and copy < write

      refuse = Enum.at(writes, refusal)
      assert Enum.join(refuse["when"], " ") =~ "lagrange_serve_static_foreign"

      assert Enum.join(refuse["when"], " ") =~
               "not (lagrange_serve_static.adopt | default(false))"

      assert refuse["ansible.builtin.fail"]["msg"] =~ "{{ lagrange_serve_static_file }}"
      assert refuse["ansible.builtin.fail"]["msg"] =~ "adopt: true"

      keep = Enum.at(writes, copy)["ansible.builtin.copy"]
      assert keep["src"] == "{{ lagrange_serve_static_file }}"
      assert keep["dest"] == "{{ lagrange_serve_static_file }}.pre-adopt"
      assert keep["remote_src"] == true
      assert keep["force"] == false

      assert Enum.join(Enum.at(writes, copy)["when"], " ") =~
               "lagrange_serve_static.adopt | default(false)"
    end

    test "a file counts as the role's by the header prefix the pruning script uses" do
      defaults = YamlElixir.read_from_file!(Path.join(@loop_host, "defaults/main.yml"))
      prefix = defaults["lagrange_serve_header_prefix"]
      assert prefix == "# Written by the loop_host role"

      assert File.read!(Path.join(@loop_host, "files/lagrange-serve-sites")) =~
               "prefix='#{prefix}'"

      for file <- ~w(serve-static.caddy.j2 serve-site.caddy.j2 serve-Caddyfile.j2) do
        assert File.read!(template(file)) |> String.starts_with?(prefix)
      end
    end
  end
end
