defmodule Axonn.Promoted.GiveTestsTheirContextByDeclaration.UnknownNameTest do
  @moduledoc "`testing/FR-024`: a test names its context instead of building it."
  use Axonn.Platform.DataCase, async: true

  @tag scenario: "testing/FR-024/S3"
  test "an unknown name is refused, naming it and the known names" do
    error =
      assert_raise ArgumentError, fn -> Axonn.TestKit.Context.build(%{given: [:projekt]}) end

    assert error.message =~ ":projekt"
    for name <- [:tenant, :scope, :member], do: assert(error.message =~ inspect(name))
  end
end
