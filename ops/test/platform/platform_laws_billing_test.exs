defmodule Ops.Platform.PlatformLawsBillingTest do
  @moduledoc """
  `testing/FR-1636/S1` and `S2`: `lagrange_billing` runs its domain's derived suites and laws through
  `LagrangeTestKit.start_platform/1` and the config in `config/test.exs`, and a fault in one of its
  resources fails a derived example that names the resource. The package's suite runs in a child
  `mix test`, as a developer runs it.
  """
  # protects: testing/FR-1636
  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 1_800_000

  @root Path.expand("../../..", __DIR__)
  @mounted "LagrangeTestKit.Mounted"

  defp mix(dir, args) do
    # A gate lane's selection and gate are its own; the child is a whole product run,
    # with a partition of its own so its database is not the parent's.
    System.cmd("mix", args,
      cd: dir,
      env:
        Gatehouse.Tests.ChildEnv.env([
          {"MIX_ENV", "test"},
          {"MIX_DEPS_PATH", Path.join(@root, "deps")},
          {"MIX_BUILD_PATH", nil},
          {"MIX_TEST_PARTITION", "platform-laws-#{System.unique_integer([:positive])}"}
        ]),
      stderr_to_stdout: true
    )
  end

  @tag scenario: "testing/FR-1636/S1"
  test "billing's domain gets its derived suites once and the inventory gate passes" do
    package = Path.join(@root, "packages/lagrange_billing")

    {output, status} = mix(package, ["test", "--trace"])
    assert status == 0, tail(output)

    # The hand module of `verification/FR-1233/S2` holds the domain suite, so the mount adds the
    # others and never a second copy of the held one (`testing/FR-1621/S2`).
    assert output =~ "#{@mounted}.Lagrange.Examples.Matrix.Lagrange.Billing"
    refute output =~ "#{@mounted}.Lagrange.Examples.Domain.Lagrange.Billing"
    assert output =~ "Lagrange.Billing.DerivedExamplesTest"

    {inventory, status} = mix(package, ["lagrange_test_kit.inventory"])
    assert status == 0, tail(inventory)
    assert inventory =~ "Lagrange.Billing.CreditPack"
    assert inventory =~ "0 uncovered"
  end

  @tag scenario: "testing/FR-1636/S2"
  test "a resource with its policy removed fails a derived example that names it", %{
    tmp_dir: tmp
  } do
    copy = copy_tree(tmp)
    resource = Path.join(copy, "packages/lagrange_billing/lib/lagrange/billing/credit_pack.ex")
    source = File.read!(resource)
    policies = ~r/  policies do\n.*?\n  end\n/s
    assert source =~ policies
    File.write!(resource, String.replace(source, policies, "", global: false))

    {output, status} = mix(Path.join(copy, "packages/lagrange_billing"), ["test", "--force"])

    assert status != 0, tail(output)
    assert output =~ ~r/\d+\) test .*CreditPack/, tail(output)
    assert output =~ "Lagrange.Billing.CreditPack", tail(output)
  end

  # A tree whose `packages/lagrange_billing` is a copy and whose other packages are the real ones.
  defp copy_tree(tmp) do
    File.rm_rf!(tmp)
    packages = Path.join(tmp, "packages")
    File.mkdir_p!(packages)
    File.ln_s!(Path.join(@root, "mix.lock"), Path.join(tmp, "mix.lock"))

    for name <- File.ls!(Path.join(@root, "packages")), name != "lagrange_billing" do
      File.ln_s!(Path.join([@root, "packages", name]), Path.join(packages, name))
    end

    copy = Path.join(packages, "lagrange_billing")
    File.cp_r!(Path.join(@root, "packages/lagrange_billing"), copy)

    # The copy's path dependencies name the real packages by absolute path, so they match the
    # paths the real packages give the same dependencies.
    mix = Path.join(copy, "mix.exs")

    File.write!(
      mix,
      mix
      |> File.read!()
      |> String.replace("path: \"../../packages/", "path: \"#{@root}/packages/")
      |> String.replace("path: \"../", "path: \"#{@root}/packages/")
    )

    # A build's `priv` of a dependency is a relative link into `deps`; point each at the real one.
    for link <- Path.wildcard(Path.join(copy, "_build/*/lib/*/*")),
        {:ok, target} <- [File.read_link(link)],
        Path.type(target) == :relative do
      original =
        link
        |> Path.relative_to(copy)
        |> then(&Path.join(@root, "packages/lagrange_billing/#{&1}"))

      File.rm!(link)
      File.ln_s!(Path.expand(target, Path.dirname(original)), link)
    end

    # Its migrations are the real ones, named by the real paths.
    config = Path.join(copy, "config/test.exs")

    File.write!(
      config,
      config
      |> File.read!()
      |> String.replace("__DIR__", ~s|"#{@root}/packages/lagrange_billing/config"|)
    )

    tmp
  end

  defp tail(output), do: output |> String.split("\n") |> Enum.take(-40) |> Enum.join("\n")
end
