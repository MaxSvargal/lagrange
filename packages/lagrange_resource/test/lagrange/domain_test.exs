defmodule Lagrange.DomainTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  defp compile(body) do
    name = "Lagrange.DomainTest.D#{System.unique_integer([:positive])}"
    module = Module.concat([name])

    warnings =
      capture_io(:stderr, fn ->
        Code.compile_string("defmodule #{name} do\n#{body}\nend")
        module.__verify_spark_dsl__(module)
      end)

    {module, warnings}
  end

  @tag scenario: "verification/FR-086/S1"
  test "Spark still reads the domain's options" do
    {domain, warnings} =
      compile("""
      use Lagrange.Domain,
        ash: [otp_app: :lagrange_resource, validate_config_inclusion?: false],
        boundary: [check: [in: false, out: false]]
      """)

    assert domain.spark_is() == Ash.Domain
    assert warnings == ""
  end

  @tag scenario: "verification/FR-086/S2"
  test "the boundary sees its own options" do
    {domain, _} =
      compile("""
      use Lagrange.Domain,
        ash: [validate_config_inclusion?: false],
        boundary: [check: [in: false, out: false]]
      """)

    assert [%{opts: [check: [in: false, out: false]]}] = domain.__info__(:attributes)[Boundary]
  end

  @tag scenario: "verification/FR-086/S3"
  test "a domain with no boundary option does not compile" do
    assert_raise ArgumentError, ~r/requires `boundary:`/, fn ->
      compile("use Lagrange.Domain, ash: [validate_config_inclusion?: false]")
    end
  end
end
