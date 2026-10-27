# guards: design/FR-336, design/FR-337
defmodule LagrangeApp.WhoTest do
  use ExUnit.Case, async: true

  import LagrangeApp.Who

  @user %{id: "u1"}
  @signed_in %{user: @user, organization_id: "o1"}
  @visitor %{user: nil, organization_id: nil}

  test "a scope is added to the read's options" do
    read = as(member(@signed_in), &{:ok, &1})
    assert read.(query: []) == {:ok, [query: [], actor: @user, tenant: "o1"]}
    assert as(person(@signed_in), &{:ok, &1}).([]) == {:ok, [actor: @user]}
  end

  test "no scope reads nothing" do
    read = as(member(@visitor), fn _opts -> flunk("read without a scope") end)
    assert read.(query: []) == {:ok, []}
  end

  test "a person without an organization is no member" do
    assert member(%{user: @user, organization_id: nil}) == nil
    assert person(@visitor) == nil
    assert user_id(@signed_in) == "u1"
    assert user_id(@visitor) == nil
  end
end
