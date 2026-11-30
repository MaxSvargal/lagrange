defmodule LagrangeTestKit.MountedDerivedTest do
  @moduledoc """
  `LagrangeTestKit.start/0` mounts the derived suites of the product's domains
  (`testing/FR-1621`). The derived suites live in `lagrange_resource`, which depends on this
  package, so the fixture app carries stand-ins named as they are (`Lagrange.Examples.Domain`
  and `Matrix`) that print a probe line per module that runs; the kit's own mounting, its hand
  module check and its switch are what is under test.
  """
  # protects: testing/FR-1621 - the derived suites run with no product test file, once, and not when turned off
  use ExUnit.Case, async: true

  alias KitTest.ChildSuite

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 240_000

  @lib ~S"""
  defmodule Fixture.Domain do
    use Ash.Domain, validate_config_inclusion?: false
    resources do
    end
  end

  defmodule Lagrange.Examples.Domain do
    defmacro __using__(opts) do
      domain = Macro.expand(Keyword.fetch!(opts, :domain), __CALLER__)
      name = Module.concat(__CALLER__.module, "Companion")

      quote do
        defmodule unquote(name) do
          use ExUnit.Case

          test "derived suite" do
            IO.puts("\nprobe ran_domain_#{inspect(unquote(__CALLER__.module))}=1")
          end
        end
      end
    end
  end

  defmodule Lagrange.Examples.Matrix do
    defmacro __using__(opts) do
      domain = Macro.expand(Keyword.fetch!(opts, :domain), __CALLER__)

      quote do
        test "matrix" do
          IO.puts("\nprobe ran_matrix_#{inspect(__MODULE__)}=1")
        end
      end
    end
  end
  """

  @hand ~S"""
  defmodule Fixture.HandTest do
    use ExUnit.Case
    use Lagrange.Examples.Domain, domain: Fixture.Domain

    test "hand" do
      IO.puts("\nprobe ran_hand=1")
    end
  end
  """

  defp config(extra \\ "") do
    """
    config :fixture, ash_domains: [Fixture.Domain]
    config :lagrange_test_kit, LagrangeTestKit, #{extra}app: :fixture, exunit: []
    """
  end

  defp suite(dir, config, tests) do
    ChildSuite.run(
      dir,
      Map.merge(
        %{"lib/fixture.ex" => @lib, "test/test_helper.exs" => "LagrangeTestKit.start()\n"},
        tests
      ),
      config
    )
  end

  defp ran(output),
    do:
      output |> ChildSuite.probes() |> Map.keys() |> Enum.filter(&String.starts_with?(&1, "ran_"))

  @tag scenario: "testing/FR-1621/S1"
  test "a domain and no test file: each derived suite of the domain runs", %{tmp_dir: dir} do
    {output, status} = suite(dir, config(), %{})

    assert status == 0, output

    assert Enum.sort(ran(output)) == [
             "ran_domain_LagrangeTestKit.Mounted.Lagrange.Examples.Domain.Fixture.Domain",
             "ran_matrix_LagrangeTestKit.Mounted.Lagrange.Examples.Matrix.Fixture.Domain"
           ]
  end

  @tag scenario: "testing/FR-1621/S2"
  test "a hand module over the domain is not run twice", %{tmp_dir: dir} do
    {output, status} = suite(dir, config(), %{"test/hand_test.exs" => @hand})

    assert status == 0, output
    probes = ran(output)

    assert "ran_hand" in probes
    refute Enum.any?(probes, &String.starts_with?(&1, "ran_domain_LagrangeTestKit.Mounted"))
    assert Enum.any?(probes, &String.starts_with?(&1, "ran_matrix_LagrangeTestKit.Mounted"))
  end

  @tag scenario: "testing/FR-1621/S3"
  test "derived: false runs no derived example", %{tmp_dir: dir} do
    {output, status} =
      suite(dir, config("derived: false, "), %{
        "test/hand_test.exs" =>
          "defmodule Fixture.NoneTest do\n  use ExUnit.Case\n  test \"x\", do: :ok\nend\n"
      })

    assert status == 0, output
    assert ran(output) == []
  end
end
