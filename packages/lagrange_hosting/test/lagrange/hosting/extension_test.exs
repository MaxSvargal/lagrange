defmodule Lagrange.Hosting.ExtensionTest do
  # Sync: node_global, app_env -- `Declaration.load!/0` writes a persistent term and the product is app env.
  use ExUnit.Case, async: false

  alias Lagrange.Hosting.Extension
  alias Lagrange.Platform.Application, as: Platform
  alias Lagrange.Platform.Bulkhead
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Product.Declaration

  defmodule Builder do
    use Lagrange.Product

    identity do
      name("Builder")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.ModelAccess.Extension)
      extension(Lagrange.Hosting.Extension, options: [product: Lagrange.Hosting.TestPort])
    end
  end

  defmodule Portless do
    use Lagrange.Product

    identity do
      name("Portless")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Hosting.Extension)
    end
  end

  defmodule Storefront do
    use Lagrange.Product

    identity do
      name("Storefront")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.ModelAccess.Extension)
      extension(Lagrange.Storage.Extension)
    end
  end

  defmodule Sectionless do
    use Lagrange.Product

    identity do
      name("Sectionless")
      currency(:usd)
    end
  end

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine.Roles.Model =>
        Keyword.put(
          Lagrange.Engine.Config.of(Lagrange.Engine.Roles.Model),
          :verify_at_boot?,
          false
        )
    })

    LagrangeTestKit.Config.with_config(:lagrange_hosting, %{
      sandbox_image_autobuild: false,
      recover_sandboxes_at_boot?: false
    })

    on_exit(fn -> Declaration.load!() end)
  end

  defp registering(product),
    do: LagrangeTestKit.Config.with_config(:lagrange_kernel, %{product: product})

  defp oban, do: Lagrange.Platform.oban_config(TestRepo, queues: [commands: 1])

  defp children do
    TestRepo
    |> Lagrange.Platform.tree([], oban: oban())
    |> Enum.flat_map(&Bulkhead.children/1)
    |> Enum.map(&module/1)
  end

  defp module(%{start: {module, _fun, _args}}), do: module
  defp module(%{id: id}), do: id
  defp module({module, _arg}), do: module
  defp module(module) when is_atom(module), do: module

  defp crontab do
    oban()[:plugins]
    |> List.wrap()
    |> Enum.flat_map(fn
      {Oban.Plugins.Cron, options} -> Keyword.get(options, :crontab, [])
      _plugin -> []
    end)
    |> Enum.map(&elem(&1, 1))
  end

  defp hosting?(module), do: match?(["Lagrange", "Hosting" | _rest], Module.split(module))

  @tag scenario: "platform/FR-034/S3"
  test "a product without the extension starts no hosting child, queue or schedule" do
    registering(Storefront)

    refute Enum.any?(children(), &hosting?/1)
    refute Enum.any?(crontab(), &hosting?/1)
    refute Enum.any?(Keyword.keys(Extension.queues()), &Keyword.has_key?(oban()[:queues], &1))

    refute :app_hosting in Enum.flat_map(
             Platform.extensions(),
             &Lagrange.Extension.get(elem(&1, 0), :provides)
           )

    assert Lagrange.ModelAccess.Supervisor in children()
  end

  test "a product registering the extension starts its children, queues and schedules" do
    registering(Builder)

    assert Lagrange.Hosting.RefusalCollector in children()
    assert Lagrange.Hosting.Reconcile in crontab()
    assert oban()[:queues][:deployment] == 2
    assert Lagrange.Hosting.Product.impl() == Lagrange.Hosting.TestPort
  end

  defp ash_domains_check, do: Enum.find(Platform.diagnose(), &(&1.check == "ash_domains"))

  test "a product whose config lists the extension's domains boots without an ash_domains warning" do
    registering(Builder)

    assert %{status: :ok} = ash_domains_check()
  end

  test "a product whose config leaves out an extension domain is warned at boot" do
    registering(Builder)
    LagrangeTestKit.Config.with_config(:lagrange_hosting, %{ash_domains: [Lagrange.Hosting]})

    assert %{status: :warn, fix: fix} = ash_domains_check()
    assert fix =~ "the Ash domain Lagrange.Hosting.Routing, which no `ash_domains` app env lists"
    refute fix =~ "domain Lagrange.Hosting,"
  end

  @tag subject: "Lagrange.Config.ash_domains/0/hosting-runs-only-when-registered"
  test "hosting's domains and participant follow its registration" do
    registering(Builder)
    assert Lagrange.Hosting.Routing in Lagrange.Config.ash_domains()
    assert Lagrange.Hosting.TenantLifecycle in Lagrange.Tenancy.Lifecycle.participants()

    registering(Storefront)
    refute Lagrange.Hosting.Routing in Lagrange.Config.ash_domains()
    refute Lagrange.Hosting.TenantLifecycle in Lagrange.Tenancy.Lifecycle.participants()
  end

  defp scheduled do
    domains = Lagrange.Config.ash_domains()
    plain = oban()
    {_plugin, cron} = List.keyfind(AshOban.config(domains, plain)[:plugins], Oban.Plugins.Cron, 0)
    {_plugin, gathered} = List.keyfind(plain[:plugins], Oban.Plugins.Cron, 0)

    for {_schedule, worker, _opts} <- cron[:crontab] -- gathered[:crontab], do: worker
  end

  @tag subject: "platform/FR-072/S6/no-section-leaves-out-an-optional-package-s-domains"
  test "a product with no section holds no domain of an optional package" do
    registering(Sectionless)

    refute Lagrange.Hosting.Routing in Lagrange.Config.ash_domains()
    assert Lagrange.Engine in Lagrange.Config.ash_domains()
    refute Lagrange.Hosting.TenantLifecycle in Lagrange.Tenancy.Lifecycle.participants()
  end

  @tag subject: "platform/FR-072/S6/no-section-migrates-each-default-package"
  test "a product with no section migrates each default package and no optional one" do
    registering(Sectionless)

    paths = Lagrange.Platform.Migrations.paths(TestRepo)

    for extension <- Platform.default_extensions(),
        path = Lagrange.Extension.get(extension, :migrations_path),
        do: assert(path in paths, "#{inspect(extension)} left #{path} out")

    assert Application.app_dir(:lagrange_model_access, "priv/repo/migrations") in paths
    refute Application.app_dir(:lagrange_hosting, "priv/repo/migrations") in paths
  end

  @tag subject: "platform/FR-086/the-platform-schedules-each-running-package-s-triggers"
  test "AshOban finds every queue and schedules only what the running packages declare" do
    always = [
      Lagrange.Accounts.ApiIdempotencyKey.AshOban.ActionWorker.Prune,
      Lagrange.Accounts.InboxEntry.AshOban.ActionWorker.Prune,
      Lagrange.Integrations.ExchangeLogEntry.AshOban.ActionWorker.Prune,
      Lagrange.Effects.Run.AshOban.ActionWorker.Prune,
      Lagrange.Outbox.SignalReceipt.AshOban.ActionWorker.Prune,
      Lagrange.Engine.ClientError.AshOban.Scheduler.PurgeStale,
      Lagrange.Engine.Gate.AshOban.Scheduler.Expire,
      Lagrange.Engine.Run.AshOban.Scheduler.Abandoned,
      Lagrange.Engine.Run.AshOban.Scheduler.LapsedStage,
      Lagrange.Engine.Run.AshOban.Scheduler.Stranded,
      Lagrange.Observability.Event.AshOban.ActionWorker.Prune,
      Lagrange.Observability.Rollup.AshOban.ActionWorker.Prune
    ]

    model_access = [Lagrange.ModelAccess.MediaJob.AshOban.ActionWorker.Poll]
    storage = [Lagrange.Assets.Asset.AshOban.ActionWorker.Sweep]

    hosting = [
      Lagrange.Hosting.Beam.GatewaySample.AshOban.ActionWorker.Prune,
      Lagrange.Hosting.Beam.SandboxSample.AshOban.ActionWorker.Prune,
      Lagrange.Hosting.Routing.AuthorizationRecord.AshOban.ActionWorker.Prune
    ]

    for {product, expected} <- [
          {Sectionless, always ++ model_access ++ storage},
          {Storefront, always ++ model_access ++ storage},
          {Builder, always ++ model_access ++ hosting}
        ] do
      registering(product)
      assert Enum.sort(scheduled()) == Enum.sort(expected)
    end
  end

  @tag subject: "Lagrange.Hosting.Extension.children/1/docker-owner"
  test "hosting owns its Docker sandboxes by its database" do
    LagrangeTestKit.State.global_config(:ex_sandbox, docker: [])
    registering(Builder)
    children()

    repo = Lagrange.Config.get_env(:lagrange_kernel, :repo).config()
    owner = "#{repo[:otp_app]}/#{repo[:database]}"
    assert Application.get_env(:ex_sandbox, :docker)[:owner] == owner
  end

  @tag subject: "Lagrange.Hosting.Extension.children/1/docker-owner"
  test "a configured Docker owner is kept" do
    LagrangeTestKit.State.global_config(:ex_sandbox, docker: [owner: "configured"])
    registering(Builder)
    children()

    assert Application.get_env(:ex_sandbox, :docker)[:owner] == "configured"
  end

  @tag scenario: "platform/FR-034/S4"
  test "registering the extension without a product port stops the boot" do
    registering(Portless)

    message = assert_raise(ArgumentError, &Platform.check_boot!/0).message
    assert message =~ "Lagrange.Hosting.Extension product_port"
    assert message =~ "`:product` option"
  end
end
