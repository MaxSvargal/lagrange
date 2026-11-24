defmodule Lagrange.TestKit.Journey.ProductScreenTest do
  @moduledoc "`verification/FR-034`: a journey drives a product's own screen, signed in as its actor."
  # protects: an actor's visits carry the session sign_in_as: gave, and a journey without an actor visits signed out
  use Lagrange.TestKitWeb.Fixture.ConnCase, async: true

  alias Lagrange.TestKitWeb.Fixture

  defmodule Visits do
    use LagrangeWeb.Journey,
      register: false,
      sign_in_as: {Fixture.Members, :sign_in_as}

    journey :visits_twice do
      actor :member
      visit "/members/me"
      expect shows: [part: "email"]
      visit "/members/sessions"
      expect shows: [part: "sessions"]
    end

    journey :visits_after_an_act do
      actor :member
      visit "/members/me"
      act :reads_the_page, needs: :live
      visit "/members/sessions"
      expect shows: [part: "sessions"]
    end

    journey :visits_signed_out do
      visit "/members/me"
      expect shows: [part: "email"]
    end

    def reads_the_page(%{conn: conn}),
      do: assert(conn |> get("/members/me") |> html_response(200) =~ "@")
  end

  defp run(suite, journey, context) do
    key = "journey:#{inspect(suite)}/#{journey}"
    test = Enum.find(suite.__ex_unit__().tests, &(&1.tags.subject == key))
    apply(suite, test.name, [Map.merge(%{module: suite, test: test.name}, context)])
  end

  @tag scenario: "verification/FR-034/S4"
  @tag subject: "verification/FR-034/S4/every-visit-is-signed-in"
  test "every visit after the actor is signed in, through one sign-in", %{conn: conn} do
    run(Visits, :visits_twice, %{conn: conn})
    assert_received {:signed_in, :member}
    refute_received {:signed_in, _role}

    run(Visits, :visits_after_an_act, %{conn: conn})
  end

  @tag scenario: "verification/FR-034/S4"
  @tag subject: "verification/FR-034/S4/no-actor-visits-signed-out"
  test "without an actor the first visit is redirected to sign-in, named", %{conn: conn} do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        run(Visits, :visits_signed_out, %{conn: conn})
      end

    assert error.message =~ "journey :visits_signed_out, step 1"
    assert error.message =~ "/members/me"
    assert error.message =~ "/sign-in"
  end

  defmodule Browser do
    def sign_in(conn, tenant) do
      send(self(), {:browser_signed_in, tenant})
      PhoenixTest.put_endpoint(conn, Fixture.Endpoint)
    end
  end

  @tag subject: "verification/FR-034/a-browser-visit-is-signed-in-as-the-actor"
  test "a browser visit is signed in to the actor's tenant, and with no actor is not", %{
    conn: conn
  } do
    options = [
      endpoint: Fixture.Endpoint,
      browser_case: Browser,
      sign_in_as: {Fixture.Members, :sign_in_as}
    ]

    context = %{
      conn: PhoenixTest.put_endpoint(conn, Fixture.Endpoint),
      smoke: true,
      journey_options: options
    }

    visit = {:visit, ["/notes", [needs: :browser]]}

    LagrangeWeb.Journey.Runner.run(:signed_out, [visit], context)
    refute_received {:browser_signed_in, _tenant}

    LagrangeWeb.Journey.Runner.run(:signed_in, [{:actor, [:member]}, visit], context)
    assert_received {:browser_signed_in, tenant} when is_binary(tenant)
  end
end
