defmodule Lagrange.Platform.EntryTest do
  @moduledoc "The one child refuses a product config does not name (`platform/FR-086`)."
  use ExUnit.Case, async: true

  describe "platform/FR-086/S3" do
    @describetag scenario: "platform/FR-086/S3"

    @tag subject: "platform/FR-086/S3/names-both-products"
    test "the child naming another product fails naming both" do
      message =
        assert_raise ArgumentError, fn -> Lagrange.Platform.init(product: AnotherProduct) end

      assert message.message =~ "AnotherProduct"
      assert message.message =~ inspect(Lagrange.Config.get_env(:lagrange_kernel, :product))
    end
  end

  describe "platform/FR-086/S2" do
    @describetag scenario: "platform/FR-086/S2"

    @tag subject: "platform/FR-086/S2/former-functions-gone"
    test "the former boot and children functions leave a warning for the compiler" do
      {_result, diagnostics} =
        Code.with_diagnostics(fn ->
          Code.compile_string("""
          defmodule FormerProduct.Application do
            def start do
              Lagrange.Platform.Application.boot!()
              Lagrange.Platform.Application.children(FormerProduct.Repo, [])
              Lagrange.Platform.Application.oban_config(FormerProduct.Repo)
              Lagrange.Platform.Application.start_platform?()
            end
          end
          """)
        end)

      undefined = for %{severity: :warning, message: message} <- diagnostics, do: message

      for name <- ~w(boot!/0 children/2 oban_config/1 start_platform?/0) do
        assert Enum.any?(undefined, &(&1 =~ name)), name
      end
    end
  end
end
