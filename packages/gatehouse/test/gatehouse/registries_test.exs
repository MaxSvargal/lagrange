defmodule Gatehouse.RegistriesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Registries

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp failing(dir), do: dir |> Registries.check() |> elem(0)

  @tag subject: "testing/FR-307/S1"
  test "a worker on a queue only another extension declares fails naming the worker and both",
       %{tmp_dir: dir} do
    put(dir, "packages/hosting/lib/hosting/config.ex", """
    defmodule Hosting.Config do
      def jobs, do: [queues: [hosting_reconcile: 2]]
    end
    """)

    put(dir, "packages/hosting/lib/hosting/reconcile.ex", """
    defmodule Hosting.Reconcile do
      use Oban.Worker, queue: :hosting_reconcile
    end
    """)

    put(dir, "packages/platform/lib/platform/sweep.ex", """
    defmodule Platform.Sweep do
      alias Oban.Worker
      use Worker,
        queue: :hosting_reconcile,
        max_attempts: 3
    end
    """)

    assert [failing] = failing(dir)
    assert failing =~ "Platform.Sweep (packages/platform) runs on hosting_reconcile"
    assert failing =~ "packages/platform/lib/platform/sweep.ex:3"
    assert failing =~ "which only packages/hosting declares"

    put(dir, ".gatehouse.exs", "[registries: [queues: [kernel: [\"packages/hosting\"]]]]")
    assert failing(dir) == []
  end

  test "a queues/0 function declares its queues", %{tmp_dir: dir} do
    put(dir, "packages/hosting/lib/hosting/kernel.ex", """
    defmodule Hosting.Kernel do
      def queues do
        [hosting_reconcile: 2]
      end
    end
    """)

    put(dir, "packages/hosting/lib/hosting/reconcile.ex", """
    defmodule Hosting.Reconcile do
      use Oban.Worker, queue: :hosting_reconcile
    end
    """)

    assert failing(dir) == []
  end

  @tag subject: "testing/FR-307/S2"
  test "a key config sets and no code reads fails naming the key and its location",
       %{tmp_dir: dir} do
    put(dir, "config/config.exs", """
    import Config
    config :shop, Shop.Mailer, adapter: Local
    config :shop, region: "eu", retired_flag: true
    config :logger, level: :info
    """)

    put(dir, "packages/shop/lib/shop.ex", """
    defmodule Shop do
      def region, do: Application.get_env(:shop, :region, "us")
      def stray, do: Application.fetch_env!(:shop, :never_set)
    end
    """)

    put(dir, "packages/shop/lib/shop/mailer.ex", """
    defmodule Shop.Mailer do
      use Swoosh.Mailer, otp_app: :shop
    end
    """)

    assert failing(dir) == [
             "config: shop.retired_flag set at config/config.exs:3, never read"
           ]

    put(dir, ".gatehouse.exs", "[registries: [config: [products: [\"../product\"]]]]")
    assert {[], [unverified]} = Registries.check(dir)
    assert unverified =~ "shop.retired_flag set at config/config.exs:3, never read"
    assert unverified =~ "(unverified: ../product not checked out)"
  end

  @tag subject: "Gatehouse.Registries.ConfigKeys/reads-through-named-functions"
  test "a `{module, functions}` reader counts a call to each named function as a read",
       %{tmp_dir: dir} do
    put(dir, "config/config.exs", """
    import Config
    config :shop, region: "eu"
    """)

    put(dir, "packages/shop/lib/shop.ex", """
    defmodule Shop do
      def region, do: Shop.Config.moved(:shop, :region)
    end
    """)

    assert failing(dir) == ["config: shop.region set at config/config.exs:2, never read"]

    put(dir, ".gatehouse.exs", "[registries: [config: [readers: [{Shop.Config, [:moved]}]]]]")
    assert failing(dir) == []
  end

  @tag subject: "testing/FR-307/S3"
  test "runtime.exs reading a variable the template does not list fails naming it",
       %{tmp_dir: dir} do
    put(dir, ".gatehouse.exs", """
    [registries: [env: [template: ".env.example", ci_env: ["CI_TOKEN"]]]]
    """)

    put(dir, ".env.example", "DATABASE_URL=\n# SMTP_HOST=mail.local\n")

    put(dir, "config/runtime.exs", """
    import Config
    config :shop, url: System.fetch_env!("DATABASE_URL")
    config :shop, smtp: System.get_env("SMTP_HOST", "localhost")
    config :shop, ci: System.get_env("CI_TOKEN")
    config :shop, key: System.get_env("STRIPE_KEY")
    """)

    assert failing(dir) == [
             "env: STRIPE_KEY read at config/runtime.exs:5, never listed in the template"
           ]
  end

  @tag subject: "testing/FR-307/S4"
  test "a test naming a module no longer compiled fails naming the file and the module",
       %{tmp_dir: dir} do
    put(dir, "packages/shop/lib/shop/cart.ex", "defmodule Shop.Cart do\nend\n")

    put(dir, "packages/shop/test/shop/cart_test.exs", """
    defmodule Shop.CartTest do
      use ExUnit.Case
      alias Shop.{Cart, Checkout}

      describe "Cart.total/1" do
        test "sums", do: assert Cart.total([]) == 0
      end

      test "pays", do: Checkout.pay(%{})
    end
    """)

    assert failing(dir) == [
             "tests: Shop.Checkout named at packages/shop/test/shop/cart_test.exs:9, never compiled"
           ]
  end

  test "--write baselines every row, a later run passes, and a fixed row turns stale",
       %{tmp_dir: dir} do
    put(dir, "config/config.exs", "import Config\nconfig :shop, unused: 1\n")
    put(dir, "packages/shop/lib/shop.ex", "defmodule Shop do\nend\n")

    assert [_] = failing(dir)
    assert Registries.write(dir) == ["registries.baseline"]
    assert File.read!(Path.join(dir, "registries.baseline")) == "config unused shop.unused\n"
    assert failing(dir) == []
    assert Registries.write(dir) == []

    put(dir, "config/config.exs", "import Config\n")

    assert failing(dir) == [
             "registries.baseline:1: config unused shop.unused matches nothing; remove the row"
           ]

    assert Registries.write(dir) == ["registries.baseline"]
    assert failing(dir) == []
  end
end
