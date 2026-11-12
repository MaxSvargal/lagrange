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
end
