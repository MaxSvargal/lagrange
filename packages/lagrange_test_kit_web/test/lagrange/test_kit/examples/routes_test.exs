defmodule Lagrange.TestKit.Examples.RoutesTest do
  @moduledoc "`verification/FR-060`: a router's live routes are derived, signed in through the product's one option."
  # protects: a derived signed-in visit is signed in through `sign_in_as:`, and the product's case handles no tag
  use Lagrange.TestKitWeb.Fixture.ConnCase, async: true

  alias Lagrange.TestKitWeb.Fixture

  defmodule SignedIn do
    use Lagrange.Examples.Routes,
      router: Fixture.Router,
      endpoint: Fixture.Endpoint,
      case: Fixture.ConnCase,
      role: :member,
      requires: [{Fixture.MemberHook, :required}],
      sign_in: "/sign-in",
      sign_in_as: {Fixture.Members, :sign_in_as},
      register: false
  end

  defmodule Tagged do
    use Lagrange.Examples.Routes,
      router: Fixture.Router,
      endpoint: Fixture.Endpoint,
      case: Fixture.ConnCase,
      role: :member,
      requires: [{Fixture.MemberHook, :required}],
      sign_in: "/sign-in",
      register: false
  end

  defp tests(suite, suffix) do
    found = for test <- suite.__ex_unit__().tests, to_string(test.name) =~ suffix, do: test
    assert found != [], "#{inspect(suite)} derived no example named #{suffix}"
    found
  end

  defp run(suite, test, conn), do: apply(suite, test.name, [%{conn: conn}])

  @tag scenario: "verification/FR-060/S6"
  @tag subject: "verification/FR-060/S6/signed-in-through-the-option"
  test "every signed-in example is signed in through sign_in_as: and mounts", %{conn: conn} do
    for test <- tests(SignedIn, "signed in") do
      run(SignedIn, test, conn)
      assert_received {:signed_in, :member}
      refute Map.has_key?(test.tags, :signed_in)
    end
  end

  @tag subject: "verification/FR-060/the-tag-while-the-option-is-unset"
  test "while sign_in_as: is unset the signed_in: tag is emitted for the product's case", %{
    conn: conn
  } do
    for test <- tests(Tagged, "signed in") do
      assert test.tags.signed_in == :member

      error = assert_raise ExUnit.AssertionError, fn -> run(Tagged, test, conn) end
      assert error.message =~ "/sign-in"
    end
  end

  @tag scenario: "verification/FR-060/S1"
  @tag subject: "verification/FR-060/S1/signed-out-visits"
  test "a signed-out visit to a guarded route is redirected to sign-in", %{conn: conn} do
    for test <- tests(SignedIn, "signed out"), do: run(SignedIn, test, conn)
  end
end
