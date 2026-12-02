defmodule Lagrange.Resource.TenantContentOffboardingTest do
  @moduledoc "`tenancy/FR-035` S3 and S4: `offboarding :product` needs a reason and stands alone."
  use ExUnit.Case, async: true

  alias Lagrange.Resource.Test.Compile

  @tag scenario: "tenancy/FR-035/S3"
  test "offboarding by the product without a reason fails, naming the resource" do
    {module, result} = compile("offboarding(:product)")

    assert {:error, %Spark.Error.DslError{} = error} = result
    assert Exception.message(error) =~ "offboarding_reason"
    assert Exception.message(error) =~ inspect(module)

    assert {_module, {:ok, _}} =
             compile(~s{offboarding(:product)\noffboarding_reason("the product removes them")})
  end

  @tag scenario: "tenancy/FR-035/S4"
  test "offboarding by the product beside a platform treatment fails, naming both options" do
    for {declaration, option} <- [
          {~s{kept("audit")}, "kept"},
          {~s{export(false)\nexport_reason("rebuilt")}, "export"}
        ] do
      {module, result} =
        compile(
          ~s{offboarding(:product)\noffboarding_reason("the product removes them")\n} <>
            declaration
        )

      assert {:error, %Spark.Error.DslError{} = error} = result, declaration
      message = Exception.message(error)
      assert message =~ "offboarding", declaration
      assert message =~ "`#{option}`", declaration
      assert message =~ inspect(module), declaration
    end
  end

  defp compile(declaration) do
    module = Compile.unique(__MODULE__)

    source = """
    defmodule #{inspect(module)} do
      use Ash.Resource, domain: nil, extensions: [Lagrange.Resource]

      tenant_isolation do
        isolated?(false)
        reason("a test fixture")
      end

      tenant_content do
        key(:tenant_id)
        #{declaration}
      end

      attributes do
        uuid_primary_key(:id)
        attribute :tenant_id, :uuid, allow_nil?: false
      end
    end
    """

    {module, Compile.compile(source, module)}
  end
end
