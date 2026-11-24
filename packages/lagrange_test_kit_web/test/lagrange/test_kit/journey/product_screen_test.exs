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

  defmodule Presses do
    use LagrangeWeb.Journey,
      register: false,
      sign_in_as: {Fixture.Members, :sign_in_as}

    journey :ends_the_other_session do
      actor :member
      visit "/members/sessions"
      expect shows: [text: "2 sessions", text: "Current session"], hides: [text: "1 session"]
      press text: "End session"
      expect shows: [text: "1 session"], hides: [text: "End session"]
    end

    journey :ends_it_by_selector do
      actor :member
      visit "/members/sessions"
      press "[phx-value-id=other]"
      expect shows: [text: "1 session"]
    end

    journey :names_this_session do
      actor :member
      visit "/members/sessions"
      fill name: "Desk"
      press text: "Name this session"
      expect shows: [text: "Desk"], hides: [text: "This browser"]
    end

    journey :names_it_inline do
      actor :member
      visit "/members/sessions"
      press text: "Name this session", name: "Desk"
      expect shows: [text: "Desk"]
    end

    journey :presses_nothing_drawn do
      actor :member
      visit "/members/sessions"
      press text: "Sign out everywhere"
    end

    journey :presses_one_of_many do
      actor :member
      visit "/members/sessions"
      press "button"
    end

    journey :expects_no_sessions do
      actor :member
      visit "/members/sessions"
      expect shows: [text: "No sessions"]
    end
  end

  defp failure(journey, context) do
    assert_raise(ExUnit.AssertionError, fn -> run(Presses, journey, context) end).message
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

  for journey <- [
        :ends_the_other_session,
        :ends_it_by_selector,
        :names_this_session,
        :names_it_inline
      ] do
    @tag scenario: "verification/FR-034/S5"
    @tag subject: "verification/FR-034/S5/#{journey}"
    test "a product's own control is pressed: #{journey}", %{conn: conn} do
      run(Presses, unquote(journey), %{conn: conn})
    end
  end

  @tag scenario: "verification/FR-034/S6"
  @tag subject: "verification/FR-034/S6/missing-text-names-the-step"
  test "a missing text fails naming the journey, the text and the step", %{conn: conn} do
    pressed = failure(:presses_nothing_drawn, %{conn: conn})
    assert pressed =~ "journey :presses_nothing_drawn, step 2"
    assert pressed =~ "Sign out everywhere"

    expected = failure(:expects_no_sessions, %{conn: conn})
    assert expected =~ "journey :expects_no_sessions, step 2"
    assert expected =~ "No sessions"
  end

  @tag subject: "verification/FR-034/a-press-needs-one-control"
  test "a press that names more than one control fails naming it and the step", %{conn: conn} do
    message = failure(:presses_one_of_many, %{conn: conn})
    assert message =~ "journey :presses_one_of_many, step 2"
    assert message =~ "2 are drawn"
  end
end
