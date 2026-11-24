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

  defmodule Expired do
    use Lagrange.Examples.Routes,
      router: Fixture.Router,
      endpoint: Fixture.Endpoint,
      case: Fixture.ConnCase,
      role: :member,
      requires: [{Fixture.MemberHook, :required}],
      sign_in: "/sign-in",
      sign_in_as: {Fixture.Members, :sign_in_expired},
      register: false
  end

  defmodule Admitted do
    use Lagrange.Examples.Routes,
      router: Fixture.Router,
      endpoint: Fixture.Endpoint,
      case: Fixture.ConnCase,
      role: :member,
      requires: [{Fixture.MemberHook, :required}],
      sign_in: "/sign-in",
      sign_in_as: {Fixture.Members, :sign_in_expired},
      admitted: ["/account/password"],
      register: false
  end

  defmodule Except do
    use Lagrange.Examples.Routes,
      router: Fixture.Router,
      endpoint: Fixture.Endpoint,
      case: Fixture.ConnCase,
      role: :member,
      requires: [{Fixture.MemberHook, :required}],
      sign_in: "/sign-in",
      except: [:test_only],
      register: false
  end

  defmodule Only do
    use Lagrange.Examples.Routes,
      router: Fixture.Router,
      endpoint: Fixture.Endpoint,
      case: Fixture.ConnCase,
      role: :member,
      requires: [{Fixture.MemberHook, :required}],
      sign_in: "/sign-in",
      only: ["/members/me"],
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

  @tag scenario: "verification/FR-060/S3"
  @tag subject: "verification/FR-060/S3/a-redirect-nobody-listed"
  test "a redirect nobody listed fails every signed-in example, naming its route and where it went",
       %{conn: conn} do
    for test <- tests(Expired, "signed in") do
      error = assert_raise ExUnit.AssertionError, fn -> run(Expired, test, conn) end
      assert error.message =~ String.replace_prefix(to_string(test.name), "test ", "")
      assert error.message =~ "/account/password"
    end
  end

  @tag subject: "verification/FR-060/a-listed-redirect-is-admitted"
  test "a redirect the use lists is admitted", %{conn: conn} do
    for test <- tests(Admitted, "signed in"), do: run(Admitted, test, conn)
  end

  @tag scenario: "verification/FR-060/S4"
  @tag subject: "verification/FR-060/S4/except-leaves-a-live-session-out"
  test "except: derives no example for the routes it names and lists each with that reason" do
    for path <- ["/test/notes", "/test/notes/all"] do
      refute Enum.any?(Except.__ex_unit__().tests, &(to_string(&1.name) =~ path))

      assert {path, "left out by except: [:test_only]"} in Except.__lagrange_underivable__()
      assert [_ | _] = tests(Tagged, path)
    end

    assert [_ | _] = tests(Except, "/members/me signed in")
  end

  @tag scenario: "verification/FR-060/S4"
  @tag subject: "verification/FR-060/S4/only-keeps-the-named-routes"
  test "only: derives the routes it names and lists every other with that reason" do
    assert Enum.all?(Only.__ex_unit__().tests, &(to_string(&1.name) =~ "/members/me"))
    assert {"/notes", ~s(left out by only: ["/members/me"])} in Only.__lagrange_underivable__()
    assert [_ | _] = tests(Only, "/members/me signed in")
  end

  @tag subject: "verification/FR-060/a-use-that-derives-nothing"
  test "a use that derives no example does not compile, naming the router and the filters" do
    error =
      assert_raise CompileError, fn ->
        Code.eval_string("""
        use Lagrange.Examples.Routes,
          router: Lagrange.TestKitWeb.Fixture.Router,
          endpoint: Lagrange.TestKitWeb.Fixture.Endpoint,
          case: Lagrange.TestKitWeb.Fixture.ConnCase,
          role: :member,
          requires: [],
          sign_in: "/sign-in",
          only: ["/nowhere"]
        """)
      end

    assert Exception.message(error) =~ "Lagrange.TestKitWeb.Fixture.Router"
    assert Exception.message(error) =~ ~s(only: ["/nowhere"])
  end
end
