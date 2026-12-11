defmodule LagrangeHost.LoopServeTest do
  @moduledoc "`deployment/FR-345`: a loop row's `serve:`, its staging on the loop host behind basic auth."
  use ExUnit.Case, async: true

  @loop_rows "ops/ansible/inventory/group_vars/all/loop.yml"
  @serve %{
    "domain" => "shop.example.test",
    "port" => 4950,
    "release" => "shop",
    "migrate" => "Shop.Release.migrate()"
  }

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()
  @loop_host Path.join(@roles, "loop_host")
  @hash "$2a$14$abcdefghijklmnopqrstuuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ012"

  defp tasks(file), do: YamlElixir.read_from_file!(Path.join(@loop_host, "tasks/#{file}"))
  defp task(file, name), do: Enum.find(tasks(file), &(&1["name"] =~ name))

  defp render(template, dir, vars) do
    dest = Path.join(dir, Path.basename(template, ".j2"))

    facts =
      for name <- ["serve name", "names and paths"],
          reduce: %{},
          do: (acc -> Map.merge(acc, task("serve_row.yml", name)["ansible.builtin.set_fact"]))

    {out, status} =
      System.cmd(
        @render,
        [template, dest, "@" <> Path.join(@loop_host, "defaults/main.yml")] ++
          [JSON.encode!(Map.merge(facts, vars))],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  defp row_vars(serve, values) do
    %{
      "lagrange_loop_group" => "shop",
      "lagrange_loop_owner" => %{"name" => "dev1"},
      "lagrange_loop_repos" => [%{"name" => "shop", "branch" => "main", "serve" => serve}],
      "lagrange_serve_row" => %{"name" => "shop", "serve" => serve},
      "lagrange_serve_values" => values
    }
  end

  defp template(name), do: Path.join(@loop_host, "templates/#{name}")

  defp check(serve, opts \\ []) do
    LagrangeHost.LoopRows.check(
      %{"name" => "dev1"},
      nil,
      [%{"name" => opts[:name] || "shop", "branch" => "main", "serve" => serve}],
      [%{"name" => "dev1"}, %{"name" => "pool", "user" => "dev2"}],
      "loop.yml"
    )
  end

  describe "deployment/FR-345/S3" do
    @describetag scenario: "deployment/FR-345/S3"
    @describetag subject: "deployment/FR-345/S3"

    test "a serve port the host reserves or a slot holds is refused naming the row and the port" do
      for port <- [5432, 22, 80, 443, 2019, 3901, 4000, 5433, 6432, 9000, 4102, 4370, 4369, 7005] do
        assert {:error, message} = check(%{@serve | "port" => port})
        assert message =~ "shop" and message =~ "#{port}", message
      end
    end

    test "a serve without one of domain, port, release or migrate is refused naming the key" do
      for key <- ~w(domain port release migrate) do
        assert {:error, message} = check(Map.delete(@serve, key))
        assert message =~ "shop" and message =~ key, message
      end
    end

    test "a value the edge or a path cannot carry is refused" do
      for {key, value} <- [
            {"domain", "shop.example.test {\n}"},
            {"port", "4950"},
            {"port", 70_000},
            {"release", "../shop"},
            {"migrate", "A.b()\nB.c()"}
          ] do
        assert {:error, message} = check(Map.put(@serve, key, value))
        assert message =~ "shop" and message =~ key, message
      end
    end

    test "a serve account named like the loop owner or a pool user, or no account name, is refused" do
      for user <- ["dev1", "dev2", "Shop Stage"] do
        assert {:error, message} = check(Map.put(@serve, "user", user))
        assert message =~ user and message =~ "account", message
      end
    end

    test "the serve account is the row's name with -stage, so a row may share the loop group's name" do
      assert {:ok, %{repos: [%{"serve" => serve}]}} = check(@serve, name: "dev1")
      refute Map.has_key?(serve, "user")
      assert LagrangeHost.LoopRows.serve_user("dev1", serve) == "dev1-stage"
      assert LagrangeHost.LoopRows.serve_user("dev1", %{"user" => "web"}) == "web"
    end

    test "a generate entry that is no env name is refused, and secret names pass" do
      assert {:error, message} = check(Map.put(@serve, "generate", ["SECRET KEY"]))
      assert message =~ "shop" and message =~ "generate", message

      assert {:error, _} = check(Map.put(@serve, "generate", "SECRET_KEY_BASE"))

      assert {:ok, _rows} =
               check(
                 Map.put(@serve, "generate", ~w(SECRET_KEY_BASE TOKEN_SIGNING_SECRET token_salt))
               )

      sized = %{"name" => "LAGRANGE_SECRET_KEY", "bytes" => 32}
      assert {:ok, _rows} = check(Map.put(@serve, "generate", ["SECRET_KEY_BASE", sized]))
      assert {:error, _} = check(Map.put(@serve, "generate", [%{sized | "bytes" => 8}]))
      assert {:error, _} = check(Map.put(@serve, "generate", [Map.put(sized, "x", 1)]))
    end

    test "plain env follows the row env rules" do
      assert {:error, message} = check(Map.put(@serve, "env", %{"API_TOKEN" => "x"}))
      assert message =~ "API_TOKEN"

      assert {:ok, _rows} = check(Map.put(@serve, "env", %{"POOL_SIZE" => 5}))
    end

    test "a serve that is not a map is refused" do
      assert {:error, message} = check(["shop.example.test"])
      assert message =~ "shop" and message =~ "serve"
    end

    test "serve.name names the staging, else the row's name, and its account follows it" do
      assert {:ok, _rows} = check(Map.put(@serve, "name", "lagrange-console"), name: "lagrange")

      assert LagrangeHost.LoopRows.serve_name("lagrange", %{"name" => "lagrange-console"}) ==
               "lagrange-console"

      assert LagrangeHost.LoopRows.serve_name("shop", @serve) == "shop"

      assert LagrangeHost.LoopRows.serve_user("lagrange", %{"name" => "lagrange-console"}) ==
               "lagrange-console-stage"
    end

    test "a serve name the platform's directories hold, given or by default, is refused" do
      for {row, serve} <- [
            {"lagrange", @serve},
            {"shop", Map.put(@serve, "name", "lagrange")},
            {"caddy", @serve},
            {"shop", Map.put(@serve, "name", "postgresql")},
            {"shop", Map.put(@serve, "name", "systemd")}
          ] do
        assert {:error, message} = check(serve, name: row)
        name = serve["name"] || row
        assert message =~ "serve name #{name}" and message =~ "/var/lib/#{name}", message
      end
    end

    test "a serve name that is no account name is refused before any path takes it" do
      for name <- ["--link", "Shop", 7, "a/b"] do
        assert {:error, message} = check(Map.put(@serve, "name", name))
        assert message =~ "serve name" and message =~ "no account name", message
      end
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "the declaration is refused when the serve account is the loop group or the host has tenants",
         %{tmp_dir: root} do
      for {fixture, rows, words} <- [
            {"loop_host", "lagrange_loop_group: shop-stage\n", ["shop-stage", "loop group"]},
            {"loop_host_tenant", "", ["shop", "lagrange_tenants"]}
          ] do
        dir = Path.join(root, fixture)
        File.cp_r!(Path.join(__DIR__, "fixtures/#{fixture}"), dir)

        File.write!(Path.join(dir, @loop_rows), """
        #{rows}lagrange_loop_owner: {name: dev1}
        lagrange_loop_repos:
          - {name: shop, branch: main, serve: #{JSON.encode!(@serve)}}
        """)

        error = assert_raise ArgumentError, fn -> LagrangeHost.load(dir) end
        for word <- words, do: assert(error.message =~ word, error.message)
      end
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a row named like the loop group serves as its -stage account", %{tmp_dir: root} do
      File.cp_r!(Path.join(__DIR__, "fixtures/loop_host"), root)

      File.write!(Path.join(root, @loop_rows), """
      lagrange_loop_group: shop
      lagrange_loop_owner: {name: dev1}
      lagrange_loop_repos:
        - {name: shop, branch: main, serve: #{JSON.encode!(@serve)}}
      """)

      assert %{kind: :loop_host} = LagrangeHost.load(root)
    end
  end

  describe "deployment/FR-345/S1" do
    @describetag scenario: "deployment/FR-345/S1"
    @describetag subject: "deployment/FR-345/S1"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "the site asks for basic auth, says noindex and proxies to the row's port",
         %{tmp_dir: dir} do
      site =
        render(
          template("serve-site.caddy.j2"),
          dir,
          row_vars(@serve, %{
            "basic_auth.hash" => @hash,
            "enter_link" => String.duplicate("a", 64),
            "enter_cookie" => String.duplicate("c", 64)
          })
        )

      assert site =~ ~r/^shop\.example\.test \{$/m
      assert site =~ ~r/basic_auth \{\s+shop #{Regex.escape(@hash)}\s+\}/
      assert site =~ ~r/^\s+header X-Robots-Tag noindex$/m
      assert site =~ ~r/^\s+reverse_proxy 127\.0\.0\.1:4950$/m

      caddyfile = render(template("serve-Caddyfile.j2"), dir, row_vars(@serve, %{}))
      assert caddyfile =~ ~r{^import /etc/caddy/serve/\*\.caddy$}m
    end

    test "a row named like the loop group runs as shop-stage, a nologin account outside the group",
         %{tmp_dir: dir} do
      unit = render(template("serve.service.j2"), dir, row_vars(@serve, %{}))

      for line <- [
            "User=shop-stage",
            "Group=shop-stage",
            "Slice=lagrange-serve.slice",
            "EnvironmentFile=/etc/shop/serve.env",
            "Environment=RELEASE_DISTRIBUTION=none",
            "ExecStart=/opt/shop/current/bin/shop start",
            "MemoryMax=2G",
            "CPUWeight=20",
            "IOWeight=20"
          ],
          do: assert(unit =~ ~r/^#{Regex.escape(line)}$/m, line)

      account = task("serve_row.yml", "nologin account")["ansible.builtin.user"]
      assert account["shell"] == "/usr/sbin/nologin"
      assert account["group"] == "{{ lagrange_serve_user }}"
      refute Map.has_key?(account, "groups")

      other =
        render(template("serve.service.j2"), dir, row_vars(Map.put(@serve, "user", "web"), %{}))

      assert other =~ ~r/^User=web$/m
    end

    test "with serve.name every account, path and unit takes that name, not the row's",
         %{tmp_dir: dir} do
      serve = Map.merge(@serve, %{"name" => "lagrange-console", "release" => "lagrange_console"})

      vars =
        Map.merge(row_vars(serve, %{}), %{
          "lagrange_loop_repos" => [%{"name" => "lagrange", "branch" => "main", "serve" => serve}],
          "lagrange_serve_row" => %{"name" => "lagrange", "serve" => serve}
        })

      unit = render(template("serve.service.j2"), dir, vars)

      for line <- [
            "User=lagrange-console-stage",
            "EnvironmentFile=/etc/lagrange-console/serve.env",
            "ExecStart=/opt/lagrange-console/current/bin/lagrange_console start"
          ],
          do: assert(unit =~ ~r/^#{Regex.escape(line)}$/m, line)

      refute unit =~ ~r{/(etc|opt|var/lib)/lagrange/}

      env =
        render(
          template("serve.env.j2"),
          dir,
          Map.put(vars, "lagrange_serve_values", %{"db_app" => "0a1b"})
        )

      assert env =~ ~r{/lagrange_console_staging"$}m
    end

    test "the release env names the host, port, app role URL, plain env and generated secrets",
         %{tmp_dir: dir} do
      serve =
        Map.merge(@serve, %{"env" => %{"POOL_SIZE" => 5}, "generate" => ["SECRET_KEY_BASE"]})

      values = %{"db_app" => "0a1b", "env.SECRET_KEY_BASE" => ~S(k+/="\x)}
      env = render(template("serve.env.j2"), dir, row_vars(serve, values))

      assert env =~ ~r/^PHX_HOST="shop\.example\.test"$/m
      assert env =~ ~r/^PORT="4950"$/m
      assert env =~ ~r/^RELEASE_DISTRIBUTION="none"$/m

      assert env =~
               ~r{^DATABASE_URL="ecto://shop_staging_app:0a1b@127\.0\.0\.1:5432/shop_staging"$}m

      assert env =~ ~r/^POOL_SIZE="5"$/m
      assert env =~ ~r/^SECRET_KEY_BASE="k\+\/=\\"\\\\x"$/m
    end

    test "the firewall opens 80 and 443 with no slot rows",
         %{tmp_dir: dir} do
      include = task("serve.yml", "firewall opens")
      assert include["ansible.builtin.include_role"]["name"] == "firewall"
      assert include["vars"]["lagrange_host_allocation"] == []

      nft =
        render(Path.join(@roles, "firewall/templates/nftables.conf.j2"), dir, %{
          "lagrange_product" => "lagrange-loop",
          "lagrange_host_allocation" => []
        })

      assert nft =~ "tcp dport { 80, 443 } accept"
      assert nft =~ "udp dport 443 accept"
    end
  end

  describe "deployment/FR-345/S2" do
    @describetag scenario: "deployment/FR-345/S2"
    @describetag subject: "deployment/FR-345/S2"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "a second converge makes no secret, so the env file is byte-identical", %{tmp_dir: dir} do
      made = task("serve_row.yml", "generated once")
      assert made["no_log"] == true

      script_src = Path.join(dir, "make.sh.j2")
      File.write!(script_src, made["ansible.builtin.shell"]["cmd"])
      secrets = Path.join(dir, "secrets")
      File.mkdir_p!(secrets)

      script =
        render(script_src, dir, %{
          "lagrange_serve" => %{"generate" => ["SECRET_KEY_BASE"]},
          "lagrange_serve_secrets" => secrets
        })

      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)

      File.write!(
        Path.join(bin, "caddy"),
        # Like caddy hash-password: bcrypt refuses a password over 72 bytes.
        "#!/bin/sh\nIFS= read -r p || exit 1\n[ ${#p} -le 72 ] || exit 1\necho \"#{@hash}\"\n"
      )

      File.chmod!(Path.join(bin, "caddy"), 0o755)
      path = bin <> ":" <> System.get_env("PATH")

      run = fn ->
        {out, status} =
          System.cmd("bash", ["-c", script], env: [{"PATH", path}], stderr_to_stdout: true)

        assert status == 0, out
        out
      end

      env = fn ->
        values =
          Map.new(~w(db_app basic_auth.hash env.SECRET_KEY_BASE), fn name ->
            {name, File.read!(Path.join(secrets, name))}
          end)

        render(
          template("serve.env.j2"),
          dir,
          row_vars(Map.put(@serve, "generate", ["SECRET_KEY_BASE"]), values)
        )
      end

      assert String.split(run.(), "\n", trim: true) ==
               ~w(db_owner db_app basic_auth env.SECRET_KEY_BASE basic_auth.hash enter_link enter_cookie)

      assert File.read!(Path.join(secrets, "db_app")) =~ ~r/\A[0-9a-f]{64}\z/
      assert byte_size(File.read!(Path.join(secrets, "basic_auth"))) == 64
      first = env.()

      assert run.() == ""
      assert env.() == first
    end

    test "a sized key is made at its size, and one of another size is made again", %{
      tmp_dir: dir
    } do
      made = task("serve_row.yml", "generated once")
      script_src = Path.join(dir, "make.sh.j2")
      File.write!(script_src, made["ansible.builtin.shell"]["cmd"])
      secrets = Path.join(dir, "secrets")
      File.mkdir_p!(secrets)

      File.write!(
        Path.join(secrets, "env.SANDBOX_CREDENTIAL_KEY"),
        Base.encode64(:crypto.strong_rand_bytes(64))
      )

      script =
        render(script_src, dir, %{
          "lagrange_serve" => %{
            "generate" => [
              "SECRET_KEY_BASE",
              %{"name" => "LAGRANGE_SECRET_KEY", "bytes" => 32},
              %{"name" => "SANDBOX_CREDENTIAL_KEY", "bytes" => 32}
            ]
          },
          "lagrange_serve_secrets" => secrets
        })

      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)
      File.write!(Path.join(bin, "caddy"), "#!/bin/sh\nread -r p; echo \"#{@hash}\"\n")
      File.chmod!(Path.join(bin, "caddy"), 0o755)
      path = bin <> ":" <> System.get_env("PATH")

      run = fn ->
        {out, 0} =
          System.cmd("bash", ["-c", script], env: [{"PATH", path}], stderr_to_stdout: true)

        String.split(out, "\n", trim: true)
      end

      made_now = run.()
      assert "env.SANDBOX_CREDENTIAL_KEY" in made_now and "env.LAGRANGE_SECRET_KEY" in made_now

      size = &byte_size(Base.decode64!(File.read!(Path.join(secrets, "env." <> &1))))
      assert size.("LAGRANGE_SECRET_KEY") == 32
      assert size.("SANDBOX_CREDENTIAL_KEY") == 32
      assert size.("SECRET_KEY_BASE") == 64
      assert run.() == []
    end

    test "a database password changes only when its secret was made this run" do
      roles = task("serve_row.yml", "owner role")["community.postgresql.postgresql_user"]
      assert roles["no_password_changes"] =~ "is not search('db_' ~ item)"
      refute Map.has_key?(roles, "update_password")

      grants = task("serve_row.yml", "app role connects")
      assert grants["when"] == "lagrange_serve_db_made is changed"
    end

    test "a plain env value the row adds lands in the env file and restarts the running release",
         %{tmp_dir: dir} do
      values = %{"db_app" => "0a1b"}
      before = render(template("serve.env.j2"), dir, row_vars(@serve, values))
      toggled = Map.put(@serve, "env", %{"SHOP_DEMO_SEED" => "enabled"})
      assert {:ok, _rows} = check(toggled)
      now = render(template("serve.env.j2"), dir, row_vars(toggled, values))

      refute before =~ "SHOP_DEMO_SEED"
      assert now =~ ~r/^SHOP_DEMO_SEED="enabled"$/m

      runs = task("serve_row.yml", "installed release runs")
      assert runs["when"] == "lagrange_serve_current.stat.exists"
      state_src = Path.join(dir, "state.j2")
      File.write!(state_src, runs["ansible.builtin.systemd_service"]["state"])

      for {env_changed, state} <- [{true, "restarted"}, {false, "started"}] do
        assert render(state_src, dir, %{
                 "lagrange_serve_env_written" => %{"changed" => env_changed},
                 "lagrange_serve_unit_written" => %{"changed" => false}
               }) == state
      end
    end
  end

  describe "deployment/FR-2626/S1" do
    @describetag scenario: "deployment/FR-2626/S1"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "the unit starts only with an installed release and stops after five failed starts in ten minutes",
         %{tmp_dir: dir} do
      unit = render(template("serve.service.j2"), dir, row_vars(@serve, %{}))
      [unit_section, _service] = String.split(unit, "[Service]")

      for line <- [
            "ConditionFileIsExecutable=/opt/shop/current/bin/shop",
            "StartLimitIntervalSec=600",
            "StartLimitBurst=5"
          ],
          do: assert(unit_section =~ ~r/^#{Regex.escape(line)}$/m, line)

      assert unit =~ ~r/^Restart=on-failure$/m
    end
  end
end
