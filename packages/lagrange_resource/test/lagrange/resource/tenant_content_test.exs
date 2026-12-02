defmodule Lagrange.Resource.TenantContentTest do
  @moduledoc "`tenancy/FR-016`: a `tenant_content` declaration the resource cannot honour is refused, naming it."
  use ExUnit.Case, async: true

  alias Lagrange.Resource.Test.Compile

  @has_many "has_many :things, __MODULE__, destination_attribute: :other_id"
  @parent "belongs_to :parent, __MODULE__, source_attribute: :other_id, attribute_type: :uuid"

  @tag subject: "tenancy/FR-016/refused"
  test "a declaration the resource cannot honour is refused, naming the resource" do
    for {declaration, message, opts} <- [
          {"key(:children)", ":children",
           relationships: @has_many, aggregates: "count :children, :things"},
          {"key(:nowhere)", ":nowhere", []},
          {"key(:other_id)", "allows nil", []},
          {"key(:tenant_id)\nfrom(:things)", "not a belongs_to", relationships: @has_many},
          {~s{key(:tenant_id)\nremoved_with(:parent)\nkept("audit")}, "kept resource",
           relationships: @parent},
          {~s{key(:tenant_id)\nkept("  ")}, "blank", []}
        ] do
      {module, result} = compile(declaration, opts)
      assert {:error, error} = result, declaration
      assert Exception.message(error) =~ message
      assert Exception.message(error) =~ inspect(module)
    end
  end

  @tag subject: "tenancy/FR-016/unowned-rows"
  test "a key that allows nil compiles once its unowned rows are explained" do
    assert {_module, {:ok, _}} =
             compile(~s{key(:other_id)\nunowned_rows("rows of no organization")})
  end

  @tag scenario: "tenancy/FR-033/S1"
  @tag subject: "tenancy/FR-033/S1"
  test "an export skip without a reason fails compilation naming the resource" do
    {module, result} = compile("key(:tenant_id)\nexport(false)")
    assert {:error, error} = result
    assert Exception.message(error) =~ "export_reason"
    assert Exception.message(error) =~ inspect(module)

    assert {_module, {:ok, _}} =
             compile(
               ~s{key(:tenant_id)\nexport(false)\nexport_reason("rebuilt from exported rows")}
             )
  end

  defp compile(declaration, opts \\ []) do
    module = Compile.unique(__MODULE__)

    source = """
    defmodule #{inspect(module)} do
      use Ash.Resource, domain: nil, extensions: [Lagrange.Resource]

      tenant_isolation do
        isolated?(false)
        reason("a test fixture")
      end

      tenant_content do
        #{declaration}
      end

      attributes do
        uuid_primary_key(:id)
        attribute :tenant_id, :uuid, allow_nil?: false
        attribute :other_id, :uuid
      end

      relationships do
        #{opts[:relationships]}
      end

      aggregates do
        #{opts[:aggregates]}
      end
    end
    """

    {module, Compile.compile(source, module)}
  end
end
