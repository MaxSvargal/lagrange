defmodule Lagrange.Resource.IsolationKitTest do
  @moduledoc "`testing/FR-1467`: the isolation kit ships in `lagrange_resource`'s `test_kit/`."
  use ExUnit.Case, async: true

  @tag subject: "testing/FR-1467/the-kit-ships-in-test-kit"
  test "the isolation kit is compiled from test_kit/, which the package ships" do
    source = Lagrange.Resource.Test.Isolation.module_info(:compile)[:source] |> List.to_string()
    assert String.ends_with?(source, "/lagrange_resource/test_kit/lagrange/test_kit/isolation.ex")
    assert "test_kit" in Mix.Project.config()[:package][:files]
  end
end
