defmodule Lagrange.Product.UpgradeRemovedPackagesTest do
  @moduledoc "A pin bump moves a product off a removed package (`platform/FR-125`)."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test

  alias Lagrange.Product.Upgrade

  @attribute_style ~S'''
  defmodule Shop.MixProject do
    use Mix.Project

    @lagrange System.get_env("LAGRANGE_PATH") || Path.expand("../../deps/lagrange", __DIR__)

    def project, do: [app: :shop, version: "0.1.0", deps: deps()]

    defp deps do
      [
        {:lagrange_engine, path: "#{@lagrange}/packages/lagrange_engine", env: Mix.env()},
        {:lagrange_platform, path: "#{@lagrange}/packages/lagrange_platform", env: Mix.env()},
        {:lagrange_kernel, path: "#{@lagrange}/packages/lagrange_kernel", env: Mix.env()},
        {:lagrange_billing, path: "#{@lagrange}/packages/lagrange_billing", env: Mix.env()},
        {:lagrange_storage, path: "#{@lagrange}/packages/lagrange_storage", env: Mix.env()},
        {:lagrange_resource, path: "#{@lagrange}/packages/lagrange_resource", env: Mix.env()}
      ]
    end
  end
  '''

  @function_style ~S'''
  defmodule Studio.MixProject do
    use Mix.Project

    def project, do: [app: :studio, version: "0.1.0", deps: deps()]

    defp deps do
      [
        {:lagrange_engine, path: lagrange("lagrange_engine"), env: Mix.env()},
        {:lagrange_platform, path: lagrange("lagrange_platform"), env: Mix.env()},
        {:lagrange_kernel, path: lagrange("lagrange_kernel"), env: Mix.env()},
        {:lagrange_storage, path: lagrange("lagrange_storage"), env: Mix.env()},
        {:lagrange_resource, path: lagrange("lagrange_resource"), env: Mix.env()}
      ]
    end

    defp lagrange(package),
      do: Path.join([System.get_env("LAGRANGE_PATH") || "../../deps/lagrange", "packages", package])
  end
  '''

  defp content(igniter, path),
    do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)

  defp count(text, pattern), do: length(String.split(text, pattern)) - 1

  @tag scenario: "platform/FR-125/S1"
  test "a product that lists the re-exported packages keeps one line of each and drops the removed one" do
    igniter =
      test_project(files: %{"apps/shop/mix.exs" => @attribute_style})
      |> Upgrade.replace_removed_packages()

    mix = content(igniter, "apps/shop/mix.exs")

    refute mix =~ "lagrange_platform"

    for package <- ~w(lagrange_kernel lagrange_billing lagrange_storage lagrange_resource),
        do: assert(count(mix, "{:#{package},") == 1, "#{package} is listed once in:\n#{mix}")

    assert mix =~
             ~S|{:lagrange_billing, path: "#{@lagrange}/packages/lagrange_billing", env: Mix.env()}|

    igniter
    |> apply_igniter!()
    |> Upgrade.replace_removed_packages()
    |> assert_unchanged()
  end

  @tag scenario: "platform/FR-125/S2"
  test "a product missing a re-exported package gets it in its own path style" do
    igniter =
      test_project(files: %{"apps/studio/mix.exs" => @function_style})
      |> Upgrade.replace_removed_packages()

    mix = content(igniter, "apps/studio/mix.exs")

    refute mix =~ "lagrange_platform"

    assert mix =~
             ~S|{:lagrange_billing, path: lagrange("lagrange_billing"), env: Mix.env()}|

    refute mix =~ "@lagrange"
    assert count(mix, "{:lagrange_kernel,") == 1
  end

  @tag subject: "Lagrange.Product.Upgrade.replace_removed_packages/1/leaves-a-product-without-one"
  test "a product with no removed package is left as it is" do
    test_project(
      files: %{"mix.exs" => String.replace(@attribute_style, ~r/^.*lagrange_platform.*\n/m, "")}
    )
    |> Upgrade.replace_removed_packages()
    |> assert_unchanged()
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "platform/FR-125/S3"
  test "a dry run of the kernel upgrade prints the dependency edit and writes no file", %{
    tmp_dir: tmp
  } do
    mix = Path.join(tmp, "apps/studio/mix.exs")
    File.mkdir_p!(Path.dirname(mix))
    File.write!(mix, @function_style)
    LagrangeTestKit.Shell.capture()

    # Off a terminal the task's own `--dry-run` implies `--yes`, which hides the diff.
    File.cd!(tmp, fn ->
      Igniter.new()
      |> Igniter.compose_task("lagrange_kernel.upgrade", ["0000000", "ffffffff"])
      |> Igniter.do_or_dry_run(dry_run: true)
    end)

    assert File.read!(mix) == @function_style

    printed =
      Stream.repeatedly(fn ->
        receive do
          {:mix_shell, _kind, message} -> IO.ANSI.format(message, false) |> IO.iodata_to_binary()
        after
          0 -> nil
        end
      end)
      |> Enum.take_while(& &1)
      |> Enum.join("\n")

    assert printed =~ ~r/-.*\{:lagrange_platform, path: lagrange\("lagrange_platform"\)/
    assert printed =~ ~r/\+.*\{:lagrange_billing, path: lagrange\("lagrange_billing"\)/
  end
end
