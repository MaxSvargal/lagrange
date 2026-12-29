defmodule Ops.DescribedActionsTest do
  use ExUnit.Case, async: true

  alias Ops.DescribedActions

  test "a module compiled in another worktree keeps its path in the package" do
    path = "packages/lagrange_hosting/lib/lagrange/hosting/project.ex"

    assert DescribedActions.file("/src/lagrange/" <> path, "lagrange_hosting") == path
    assert DescribedActions.file("/src/lane-7/" <> path, "lagrange_hosting") == path
  end

  test "a module outside the package's lib is not one of its resources" do
    source = "/src/lagrange/packages/lagrange_hosting/test/support/project.ex"
    assert DescribedActions.file(source, "lagrange_hosting") == nil
  end
end
