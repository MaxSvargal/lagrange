defmodule Lagrange.ModelAccess.BillingExtensionTest do
  # Sync: node_global, app_env -- `Declaration.load!/0` writes a persistent term and the product is app env.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Lagrange.Platform.Application, as: Platform
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Product.Declaration

  defmodule Charging do
    use Lagrange.Product

    identity do
      name("Charging")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.ModelAccess.Extension)
      extension(Lagrange.Billing.Extension)
    end
  end

  defmodule Free do
    use Lagrange.Product

    identity do
      name("Free")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.ModelAccess.Extension)
    end
  end

  defmodule Waived do
    use Lagrange.Product

    identity do
      name("Waived")
      currency(:usd)
    end

    extensions do
      leaves_out([Lagrange.Billing.Extension])
      extension(Lagrange.ModelAccess.Extension)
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

  defp crontab do
    oban()[:plugins]
    |> List.wrap()
    |> Enum.flat_map(fn
      {Oban.Plugins.Cron, options} -> Keyword.get(options, :crontab, [])
      _plugin -> []
    end)
    |> Enum.map(&elem(&1, 1))
  end

  @tag scenario: "platform/FR-072/S1"
  test "a product registering billing runs its queue and renewal schedule" do
    registering(Charging)

    assert oban()[:queues][:billing_events] == 2
    assert Lagrange.Billing.Workers.RenewalSweep in crontab()
  end

  @tag scenario: "platform/FR-077/S1"
  test "a product that leaves billing out starts no billing queue or schedule; no section starts both" do
    registering(Free)

    refute Keyword.has_key?(oban()[:queues], :billing_events)
    refute Lagrange.Billing.Workers.RenewalSweep in crontab()

    registering(nil)

    assert oban()[:queues][:billing_events] == 2
    assert Lagrange.Billing.Workers.RenewalSweep in crontab()
  end

  @tag subject:
         "Lagrange.Platform.Application/boot-logs-default-extensions-declaration-leaves-out"
  test "the boot logs each default extension the declaration leaves out" do
    registering(Free)

    log = capture_log(fn -> assert :ok = Platform.check_boot!() end)

    assert log =~ "leaves out Lagrange.Billing.Extension"
    assert log =~ "leaves out Lagrange.Storage.Extension"
    refute log =~ "leaves out Lagrange.ModelAccess.Extension"
  end

  @tag scenario: "platform/FR-072/S12"
  test "a default extension the section leaves out on purpose is not warned about" do
    registering(Waived)

    log = capture_log(fn -> assert :ok = Platform.check_boot!() end)

    refute log =~ "leaves out Lagrange.Billing.Extension"
    assert log =~ "leaves out Lagrange.Storage.Extension"
    refute Keyword.has_key?(oban()[:queues], :billing_events)
  end
end
