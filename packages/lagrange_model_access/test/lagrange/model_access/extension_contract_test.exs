defmodule Lagrange.ModelAccess.ExtensionContractTest do
  # Sync: node_global, app_env -- `Declaration.load!/0` writes a persistent term and the product is app env.
  use Lagrange.Platform.DataCase, async: false

  import ExUnit.CaptureLog

  alias Lagrange.Platform.Application, as: Platform
  alias Lagrange.Platform.Bulkhead
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Product.Declaration

  defmodule Worker do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def children(options), do: [{Agent, fn -> options end}]

    @impl Lagrange.Extension
    def queues, do: [{:fixture_work, 3}, {:capability, :app_hosting, {:hosted_work, 2}}]
  end

  defmodule Maintenance do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def queues, do: [maintenance: 5]
  end

  defmodule Needs do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def requires, do: [:fixture_capability]
  end

  defmodule Rates do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys, do: [{:lagrange_model_access, __MODULE__, [rates: [type: :string]]}]
  end

  defmodule Domains do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def ash_domains, do: [Lagrange.ModelAccess.ExtensionContractTest.Unlisted]
  end

  defmodule Lifecycle do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def boot do
      send(self(), {__MODULE__, :booted})
      :ok
    end

    @impl Lagrange.Extension
    def running, do: [:fixture_stage]
  end

  defmodule Registers do
    use Lagrange.Product

    identity do
      name("Registers")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.ModelAccess.ExtensionContractTest.Worker, options: [port: 7])
    end
  end

  defmodule Empty do
    use Lagrange.Product

    identity do
      name("Empty")
      currency(:usd)
    end

    extensions do
    end
  end

  defmodule Conflicting do
    use Lagrange.Product

    identity do
      name("Conflicting")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.ModelAccess.ExtensionContractTest.Maintenance)
    end
  end

  defmodule Requiring do
    use Lagrange.Product

    identity do
      name("Requiring")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.ModelAccess.ExtensionContractTest.Needs)
    end
  end

  defmodule Configured do
    use Lagrange.Product

    identity do
      name("Configured")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.ModelAccess.ExtensionContractTest.Rates)
      extension(Lagrange.ModelAccess.ExtensionContractTest.Domains)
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

  defp queues, do: Keyword.delete(oban()[:queues], :commands)

  defp module(%{start: {module, _fun, _args}}), do: module
  defp module({module, _arg}), do: module
  defp module(module) when is_atom(module), do: module

  defp boot_error, do: assert_raise(ArgumentError, &Platform.check_boot!/0).message

  @tag scenario: "platform/FR-072/S1/starts-after-core-children"
  test "a registered extension's child and queue start after the core children" do
    registering(Registers)

    modules = children()
    assert Enum.find_index(modules, &(&1 == Agent)) > Enum.find_index(modules, &(&1 == Oban))

    assert Enum.find_index(modules, &(&1 == Agent)) >
             Enum.find_index(modules, &(&1 == Lagrange.Engine.Supervisor))

    assert queues()[:fixture_work] == 3
    assert Platform.extensions() == [{Worker, [port: 7]}]
  end

  @tag scenario: "platform/FR-072/S2"
  test "a queue gated on a capability the product does not hold does not start" do
    registering(Registers)

    refute Keyword.has_key?(queues(), :hosted_work)
    assert queues()[:fixture_work] == 3
    assert queues()[:maintenance] == 1
  end

  @tag scenario: "platform/FR-072/S4"
  test "two extensions giving a queue different limits stop the boot naming both" do
    registering(Conflicting)

    message = boot_error()
    assert message =~ ":maintenance"
    assert message =~ "1 by Lagrange.Platform.Kernel"
    assert message =~ "5 by Lagrange.ModelAccess.ExtensionContractTest.Maintenance"
  end

  @tag scenario: "platform/FR-072/S5"
  test "a capability no registered extension provides stops the boot" do
    registering(Requiring)

    message = boot_error()

    assert message =~
             "Lagrange.ModelAccess.ExtensionContractTest.Needs requires the capability :fixture_capability"
  end

  @tag scenario: "platform/FR-072/S6"
  test "no section runs the default set, an empty section the kernel only" do
    default = children()
    assert Lagrange.ModelAccess.Supervisor in default

    assert Platform.extensions() == [
             {Lagrange.Billing.Extension, []},
             {Lagrange.ModelAccess.Extension, []},
             {Lagrange.Storage.Extension, []}
           ]

    assert Enum.sort(queues()) ==
             Enum.sort(
               Lagrange.Platform.Config.jobs()[:queues]
               |> Keyword.merge(Lagrange.Engine.Config.jobs()[:queues])
               |> Keyword.merge(Lagrange.Observability.Kernel.queues())
             )

    registering(Empty)
    kernel = children()
    refute Lagrange.ModelAccess.Supervisor in kernel
    assert Lagrange.Platform.Supervisor in kernel
    assert Lagrange.Engine.Supervisor in kernel
    assert Platform.extensions() == []
  end

  @tag scenario: "platform/FR-072/S11"
  test "the installed packages' application env names the default set and the unregistered layers" do
    LagrangeTestKit.Config.with_config(:lagrange_storage, %{lagrange_extensions: []})

    LagrangeTestKit.Config.with_config(:lagrange_billing, %{
      lagrange_extensions: [always: [Worker]]
    })

    assert Platform.extensions() == [{Lagrange.ModelAccess.Extension, []}]
    assert Agent in children()
    assert Lagrange.Engine.Supervisor in children()
  end

  @tag subject: "Lagrange.Platform.Application/extension-boot-and-running"
  test "an extension's boot runs after the checks pass, and its running stages hold the drain" do
    registering(Empty)
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{lagrange_extensions: []})

    LagrangeTestKit.Config.with_config(:lagrange_billing, %{
      lagrange_extensions: [always: [Lifecycle]]
    })

    assert :ok = Platform.check_boot!()
    assert_received {Lifecycle, :booted}

    {Lagrange.Platform.Drain, stages: stages} =
      Enum.find(
        Lagrange.Platform.tree(TestRepo, [], oban: oban()),
        &match?({Lagrange.Platform.Drain, _}, &1)
      )

    assert :fixture_stage in stages.()
  end

  @tag scenario: "platform/FR-072/S8"
  test "a config key of the wrong type stops the boot naming the extension, key and type" do
    registering(Configured)

    LagrangeTestKit.Config.with_config(:lagrange_model_access, %{
      Rates => [rates: ["secret-rate"]]
    })

    message = boot_error()
    assert message =~ "Lagrange.ModelAccess.ExtensionContractTest.Rates"

    assert message =~
             "`config :lagrange_model_access, Lagrange.ModelAccess.ExtensionContractTest.Rates, rates:`"

    assert message =~ "must be a string"
    refute message =~ "secret-rate"
  end

  @tag scenario: "platform/FR-072/S9"
  test "a domain missing from `ash_domains` warns and boots" do
    registering(Configured)
    LagrangeTestKit.Config.with_config(:lagrange_model_access, %{Rates => [rates: "flat"]})

    log = capture_log(fn -> assert :ok = Platform.check_boot!() end)

    assert [_one] =
             Regex.scan(~r/Lagrange.ModelAccess.ExtensionContractTest.Unlisted/, log)

    assert log =~ "Lagrange.ModelAccess.ExtensionContractTest.Domains declares the Ash domain"
  end

  @tag scenario: "platform/FR-072/S10"
  test "jobs on a queue no extension runs wait, and the boot warns with their count" do
    for _ <- 1..2,
        do: TestRepo.insert!(Oban.Job.new(%{}, worker: "Gone.Worker", queue: "gone_work"))

    assert {"gone_work", 2} in Platform.waiting(TestRepo, Keyword.keys(oban()[:queues]))

    log = capture_log(fn -> Platform.warn_waiting(TestRepo, oban()) end)
    assert [_one] = Regex.scan(~r/the queue gone_work holds 2 available jobs/, log)

    assert TestRepo.aggregate(
             from(job in Oban.Job, where: job.queue == "gone_work" and job.state == "available"),
             :count
           ) ==
             2
  end

  @tag subject: "Lagrange.Platform.Application/kernel-prefix-starts-observability-once"
  test "the kernel prefix starts observability once, and a second start is ignored" do
    assert [_one] = Enum.filter(children(), &(&1 == Lagrange.Observability.Supervisor))

    assert Enum.find_index(children(), &(&1 == Lagrange.Observability.Supervisor)) <
             Enum.find_index(children(), &(&1 == Lagrange.Platform.Supervisor))

    start_supervised!({Lagrange.Observability.Supervisor, []})
    assert :ignore = Lagrange.Observability.Supervisor.start_link([])
  end

  defp define_router(name, paths) do
    module = Module.concat([__MODULE__, name, Router])
    routes = Macro.escape(Enum.map(paths, &%{path: &1}))

    Module.create(
      module,
      quote(do: def(__routes__, do: unquote(routes))),
      Macro.Env.location(__ENV__)
    )

    on_exit(fn ->
      :code.purge(module)
      :code.delete(module)
    end)
  end

  @tag scenario: "web-shell/FR-410/S2"
  test "a declared inbound source with no mounted route stops the boot naming it" do
    define_router(Unrouted, ["/sign-in"])

    message = boot_error()
    assert message =~ "the inbound sources :telegram have no route"
    assert message =~ "lagrange_routes()"
  end

  @tag subject: "Lagrange.Platform.Application/mounted-webhook-route-boots"
  test "a router mounting the webhook route boots" do
    define_router(Routed, ["/sign-in", "/webhooks/:source"])

    assert :ok = Platform.check_boot!()
  end
end
