defmodule Lagrange.Product.ExtensionsTest do
  use ExUnit.Case, async: true

  alias Lagrange.Product.Info

  defmodule Registered do
    @behaviour Lagrange.Extension
  end

  defmodule NoSection do
    use Lagrange.Product

    identity do
      name("No section")
      currency(:usd)
    end
  end

  defmodule EmptySection do
    use Lagrange.Product

    identity do
      name("Empty section")
      currency(:usd)
    end

    extensions do
    end
  end

  defp compile_error(source) do
    ExUnit.CaptureIO.capture_io(:stderr, fn ->
      Code.compile_string(source, "fixture_product.ex")
    end)
  end

  defp product(name, extensions) do
    """
    defmodule Lagrange.Product.ExtensionsTest.#{name} do
      use Lagrange.Product

      identity do
        name("#{name}")
        currency(:usd)
      end

      extensions do
    #{Enum.map_join(extensions, "\n", &"    extension(#{&1})")}
      end
    end
    """
  end

  @tag scenario: "platform/FR-072/S3"
  test "a module that does not implement the contract does not compile" do
    message = compile_error(product("NotAnExtension", ["Lagrange.Product.Info"]))

    assert message =~ "extension Lagrange.Product.Info does not implement Lagrange.Extension"
    assert message =~ "fixture_product.ex"
  end

  @tag scenario: "platform/FR-072/S7"
  test "an extension named twice does not compile" do
    message =
      compile_error(
        product("Twice", List.duplicate("Lagrange.Product.ExtensionsTest.Registered", 2))
      )

    assert message =~ "extension Lagrange.Product.ExtensionsTest.Registered is registered twice"
    assert message =~ "fixture_product.ex"
  end

  @tag scenario: "platform/FR-072/S6"
  test "no section reads as the default set, an empty section as none" do
    assert Info.extensions(NoSection) == nil
    assert Info.extensions(EmptySection) == []
  end
end
