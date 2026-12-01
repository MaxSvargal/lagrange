defmodule LagrangeTestKit.MountedDerivedTest do
  @moduledoc """
  `LagrangeTestKit.start/0` mounts the derived suites of the product's domains
  (`testing/FR-1621`). The fixture app is a child project over the built `lagrange_resource`
  (which holds the real `Lagrange.Examples.Domain` and `Matrix`) and this package; the kit
  itself carries no compile dependency on the resource package.
  """
  # protects: testing/FR-1621 - the derived suites run with no product test file, once, and not when turned off
  use ExUnit.Case, async: true

  alias KitTest.ChildSuite

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 400_000

  @resource Path.expand("../../../lagrange_resource", __DIR__)

  # The resource package builds in its own test environment, where its derived suites and its
  # fixture product live; a build that is current costs a no-op.
  setup_all do
    {output, status} =
      System.cmd("mix", ["compile"],
        cd: @resource,
        env: [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.expand("../../deps", @resource)}],
        stderr_to_stdout: true
      )

    assert status == 0, output
    :ok
  end

  @product "Lagrange.Resource.Test.ExamplesProduct"

  defp lib(policy) do
    """
    defmodule Fixture.Entry do
      use Ash.Resource,
        domain: Fixture.Domain,
        data_layer: Ash.DataLayer.Ets,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Lagrange.Resource, Lagrange.Resource.Verification]

      ets do
        private?(true)
      end

      tenant_isolation do
        isolated?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:title, :string, allow_nil?: false, public?: true, constraints: [min_length: 3])
      end

      actions do
        defaults([:read])

        create :record do
          accept([:tenant_id, :title])
        end
      end
      #{policy}
    end

    defmodule Fixture.Domain do
      use Ash.Domain, validate_config_inclusion?: false

      resources do
        resource(Fixture.Entry)
      end
    end
    """
  end

  @policy """
  policies do
    policy action_type(:create) do
      authorize_if(Lagrange.Resource.Test.ExamplesProduct.ClerkOfRow)
    end

    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^actor(:company_id)))
    end
  end
  """

  # The decisions the fixture's policy gives, pinned as a product commits them (`verification/FR-1234`).
  @matrix "# Resource.action\tactor kind\ttenant state\tallow|refuse (verification/FR-1234)\n" <>
            for(
              {action, kind, state, decision} <- [
                {"read", "clerk", "active", "allow"},
                {"read", "clerk", "suspended", "allow"},
                {"read", "owner", "active", "allow"},
                {"read", "owner", "suspended", "allow"},
                {"read", "viewer", "active", "allow"},
                {"read", "viewer", "suspended", "allow"},
                {"record", "clerk", "active", "allow"},
                {"record", "clerk", "suspended", "refuse"},
                {"record", "owner", "active", "allow"},
                {"record", "owner", "suspended", "refuse"},
                {"record", "viewer", "active", "refuse"},
                {"record", "viewer", "suspended", "refuse"}
              ],
              into: "",
              do: "Fixture.Entry.#{action}\t#{kind}\t#{state}\t#{decision}\n"
            )

  @hand """
  defmodule Fixture.HandTest do
    use ExUnit.Case
    use Lagrange.Examples.Domain, domain: Fixture.Domain, product: #{@product}, derive: [:constraints]

    test "hand" do
      IO.puts("\\nprobe ran_hand=1")
    end
  end
  """

  defp config(extra \\ "") do
    """
    config :ash, default_string_length_count: :codepoints
    config :fixture, ash_domains: [Fixture.Domain]
    config :lagrange_test_kit, product: #{@product}
    config :lagrange_test_kit, LagrangeTestKit, #{extra}app: :fixture, exunit: [trace: true]
    """
  end

  defp suite(dir, config, policy, tests) do
    ChildSuite.run(
      dir,
      Map.merge(
        %{
          "lib/fixture.ex" => lib(policy),
          "test/test_helper.exs" => "LagrangeTestKit.start()\n",
          "test/access.matrix" => @matrix
        },
        tests
      ),
      config,
      libs: [Path.join(@resource, "_build/test/lib")],
      start: [:ash]
    )
  end

  defp mounted(output, suite) do
    prefix = "LagrangeTestKit.Mounted.Lagrange.Examples.#{suite}.Fixture.Domain"

    output
    |> String.split("\n")
    |> Enum.filter(&String.contains?(&1, prefix))
  end

  @tag scenario: "testing/FR-1621/S1"
  test "a domain and no test file: its derived examples run, refusal and access cells included",
       %{tmp_dir: dir} do
    {output, status} = suite(dir, config(), @policy, %{})

    assert status == 0, output
    assert mounted(output, "Domain") != [], output
    assert mounted(output, "Matrix") != [], output
    assert output =~ "Fixture.Entry.record title", output
    assert output =~ "Fixture.Entry/matrix", output
  end

  @tag scenario: "testing/FR-1621/S1"
  test "the mounted suites fail once the policy is removed", %{tmp_dir: dir} do
    {output, status} = suite(dir, config(), "", %{})

    assert status != 0, output
  end

  @tag scenario: "testing/FR-1621/S2"
  test "a hand module over the domain is not run twice", %{tmp_dir: dir} do
    {output, status} = suite(dir, config(), @policy, %{"test/hand_test.exs" => @hand})

    assert status == 0, output
    assert output =~ "probe ran_hand=1"
    assert mounted(output, "Domain") == [], output
    assert mounted(output, "Matrix") != [], output
  end

  @tag scenario: "testing/FR-1621/S3"
  test "derived: false runs no derived example", %{tmp_dir: dir} do
    {output, status} =
      suite(dir, config("derived: false, "), @policy, %{
        "test/none_test.exs" =>
          "defmodule Fixture.NoneTest do\n  use ExUnit.Case\n  test \"x\", do: :ok\nend\n"
      })

    assert status == 0, output
    assert mounted(output, "Domain") == []
    assert mounted(output, "Matrix") == []
  end
end
