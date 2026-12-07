defmodule LagrangeTestKit.WorldTest do
  @moduledoc """
  `testing/FR-1270`: a tier's template database holds the product's world,
  built once per digest, and a test's write to it is refused.
  """
  # protects: testing/FR-1270

  # Sync: node_global -- it builds templates on the shared server under the role lock
  use ExUnit.Case, async: false

  alias KitTest.World.{Firm, Person, Repo}
  alias KitTest.WorldProduct
  alias LagrangeTestKit.{Database, World}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 600_000

  @world [product: WorldProduct, domains: [KitTest.World]]

  setup %{tmp_dir: dir} do
    if System.get_env("DATABASE_URL"), do: flunk("needs the kit's own test server")

    file = Path.join(dir, "template")
    File.write!(file, "fr1270 #{Base.encode16(:crypto.strong_rand_bytes(4))}")
    {:ok, files: [file]}
  end

  describe "testing/FR-1270/S1" do
    @describetag scenario: "testing/FR-1270/S1"

    @tag subject: "testing/FR-1270/S1/the-world-is-built-once"
    test "two runs on one digest build the world once and both read its four members",
         %{files: files} do
      [first, second] = for _run <- 1..2, do: open(files, @world)

      assert_received {:built, _url}
      refute_received {:built, _url}

      worlds = for run <- [first, second], do: on(run, fn -> World.members(Repo) end)

      for members <- worlds do
        assert Enum.sort(Enum.map(members, &{&1.tenant_state, &1.kind})) ==
                 [{:closed, :clerk}, {:closed, :owner}, {:open, :clerk}, {:open, :owner}]
      end

      assert hd(worlds) == List.last(worlds)

      on(second, fn ->
        assert length(Enum.uniq_by(World.members(Repo), & &1.tenant)) == 2

        for %{tenant: tenant, actor: actor, kind: kind, tenant_state: state} <-
              World.members(Repo) do
          assert %{role: ^kind} = Ash.get!(Person, actor, tenant: tenant)
          assert %{state: ^state} = Ash.get!(Firm, tenant)
        end
      end)
    end
  end

  describe "testing/FR-1270/S2" do
    @describetag scenario: "testing/FR-1270/S2"

    @tag subject: "testing/FR-1270/S2/a-changed-product-module-rebuilds"
    test "a product module with one more actor kind names another template with that kind",
         %{files: files, tmp_dir: dir} do
      product = fn kinds ->
        source = """
        defmodule KitTest.GrowingProduct do
          defdelegate tenant(opts), to: KitTest.WorldProduct
          defdelegate tenant_state(firm, state), to: KitTest.WorldProduct
          defdelegate actor(kind, firm), to: KitTest.WorldProduct
          defdelegate member, to: KitTest.WorldProduct
          def actor_kinds, do: #{inspect(kinds)}
          def tenant_states, do: [:open]
        end
        """

        path = Path.join(dir, "growing_product.ex")
        File.write!(path, source)
        :code.purge(KitTest.GrowingProduct)
        :code.delete(KitTest.GrowingProduct)
        Code.compile_file(path)
        [product: KitTest.GrowingProduct, domains: [KitTest.World]]
      end

      small = product.([:owner])
      digest = World.digest(small)
      run = open(files, small)
      assert_received {:built, _url}
      assert [%{kind: :owner}] = on(run, fn -> World.members(Repo) end)

      grown = product.([:owner, :clerk])
      assert World.digest(grown) != digest
      run = open(files, grown)
      assert_received {:built, _url}

      assert [:clerk, :owner] =
               on(run, fn -> Repo |> World.members() |> Enum.map(& &1.kind) |> Enum.sort() end)
    end

    @tag subject: "testing/FR-1270/S2/a-changed-tenancy-resource"
    test "a resource of the world's domains is part of the digest, and a migration of the name",
         %{files: files} do
      assert World.digest(@world) == World.digest(@world)
      assert World.digest(@world) != World.digest(Keyword.put(@world, :domains, [KitTest.Notes]))

      name = Database.template_name(files, nil, World.digest(@world))
      assert name != Database.template_name(files)
      File.write!(hd(files), "another migration")
      assert name != Database.template_name(files, nil, World.digest(@world))
    end

    @tag subject: "testing/FR-1270/a-world-names-its-domains"
    test "a world with no accounts and tenancy domains is refused" do
      assert_raise ArgumentError, ~r/domains:/, fn ->
        World.digest(product: WorldProduct, domains: [])
      end
    end
  end

  describe "testing/FR-1270/S3" do
    @describetag scenario: "testing/FR-1270/S3"

    @tag subject: "testing/FR-1270/S3/a-write-to-the-world-is-refused"
    test "a write to the world's tenant fails naming it, and a test's own tenant is free",
         %{files: files} do
      on(open(files, @world), fn ->
        %{tenant: tenant, actor: actor} = closed_clerk()
        person = Ash.get!(Person, actor, tenant: tenant)
        firm = Ash.get!(Firm, tenant)

        refused(tenant, "UPDATE", "world_people", fn -> Ash.update!(person, %{role: :owner}) end)
        refused(tenant, "DELETE", "world_people", fn -> Ash.destroy!(person) end)
        refused(tenant, "UPDATE", "world_firms", fn -> Ash.update!(firm, %{state: :open}) end)

        refused(tenant, "INSERT", "world_people", fn ->
          Ash.create!(Person, %{role: :clerk}, tenant: tenant)
        end)

        own = WorldProduct.tenant([])
        mine = WorldProduct.actor(:clerk, own)
        assert %{role: :owner} = Ash.update!(mine, %{role: :owner}, tenant: own.id)

        refused(tenant, "UPDATE", "world_people", fn ->
          Repo.query!("UPDATE world_people SET firm_id = $1 WHERE id = $2", [
            Ecto.UUID.dump!(tenant),
            Ecto.UUID.dump!(mine.id)
          ])
        end)

        assert Ash.get!(Person, actor, tenant: tenant).role == person.role
      end)
    end

    @tag subject: "testing/FR-1270/a-sweep-restores-the-world"
    test "a sweep of the database leaves a fresh world behind", %{files: files} do
      LagrangeTestKit.Config.with_config(:lagrange_test_kit, [{World, {[Repo], @world}}])

      on(open(files, @world), fn ->
        before = World.members(Repo)
        LagrangeTestKit.DataCase.sweep!(repo: Repo)
        after_sweep = World.members(Repo)
        assert length(after_sweep) == 4
        assert MapSet.disjoint?(tenants(before), tenants(after_sweep))
        tenant = closed_clerk().tenant
        firm = Ash.get!(Firm, tenant)
        refused(tenant, "UPDATE", "world_firms", fn -> Ash.update!(firm, %{state: :open}) end)
      end)
    end
  end

  defp closed_clerk,
    do: Enum.find(World.members(Repo), &match?(%{tenant_state: :closed, kind: :clerk}, &1))

  defp tenants(members), do: MapSet.new(members, & &1.tenant)

  defp refused(tenant, write, table, fun) do
    error = assert_raise_any(fun)
    assert error =~ "the world's tenant #{tenant}"
    assert error =~ "#{write} on #{table}"
  end

  defp assert_raise_any(fun) do
    fun.()
    flunk("the write went through")
  rescue
    error in [Ash.Error.Unknown, Ash.Error.Invalid, Postgrex.Error] -> Exception.message(error)
  end

  defp open(files, world) do
    template = Database.template_name(files, nil, World.digest(world))
    test = self()

    build = fn url ->
      send(test, {:built, url})
      :ok = Repo.__adapter__().storage_up(World.login(url))
      World.as_repos([Repo], World.login(url), fn -> KitTest.World.migrate!(Repo) end)
    end

    {:run, run} =
      Database.open(%{}, "fr1270",
        template: files,
        world: World.digest(world),
        build: World.building(build, [Repo], world)
      )

    on_exit(fn ->
      Database.close(run)
      drop(run, template)
    end)

    run
  end

  defp drop(run, template) do
    {:ok, conn} = Postgrex.start_link([pool_size: 1, database: "postgres"] ++ login(run))
    Postgrex.query(conn, ~s(ALTER DATABASE "#{template}" WITH IS_TEMPLATE false), [])
    Postgrex.query!(conn, ~s(DROP DATABASE IF EXISTS "#{template}" WITH \(FORCE\)), [])
    GenServer.stop(conn)
  end

  defp login(run), do: run.url |> World.login() |> Keyword.delete(:database)

  defp on(run, fun) do
    Process.put(Repo, World.login(run.url))
    start_supervised!({Repo, pool: DBConnection.ConnectionPool, pool_size: 2, url: run.url})
    fun.()
  after
    stop_supervised!(Repo)
  end
end
