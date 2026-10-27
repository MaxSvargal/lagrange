# Promoted from openspec/changes/operator-lifecycle-commands-take-effect/contract/reenabled_operator_enrolls_again_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Promoted.OperatorLifecycleCommandsTakeEffect.ReenabledOperatorEnrollsAgainTest do
  @moduledoc """
  `operators/FR-015/S1` -- the link `enable` prints opens the enrollment form,
  and enrolling through it signs the operator in.
  `operators/FR-015/S2` -- the old password and authenticator sign nobody in
  once the operator is re-enabled, and the old authenticator stays dead after
  the new one is enrolled.

  The commands are the release's own (`Lagrange.Operators.Commands`), run in this
  process; the browser steps use the admin's routes and forms.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  alias Lagrange.Operators.Commands

  @new_password "a different long operator password"

  @moduletag given: [:operator]
  setup %{operator: operator} do
    email = to_string(operator.email)

    {:ok, _line} = Commands.disable(email)
    {:ok, line} = Commands.enable(email)
    [link] = Regex.run(~r{https?://\S+}, line)
    %{"token" => token} = link |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()

    %{email: email, path: "/enroll?" <> URI.encode_query(%{"token" => token})}
  end

  defp shown_secret(view) do
    [_all, base32] =
      Regex.run(~r{>\s*([A-Z2-7]+)\s*<}, view |> element("#totp-secret") |> render())

    Base.decode32!(base32, padding: false)
  end

  defp totp(secret, offset),
    do: NimbleTOTP.verification_code(secret, time: System.os_time(:second) + offset * 30)

  defp sign_in_as(email, password, code) do
    post(build_conn(), "/auth/operator/password/sign_in", %{
      "operator" => %{"email" => email, "password" => password, "totp_code" => code}
    })
  end

  describe "operators/FR-015/S1" do
    @describetag scenario: "operators/FR-015/S1"

    test "the printed link opens the form and enrolling signs in", ctx do
      {:ok, view, html} = live(build_conn(), ctx.path)

      refute html =~ "used, expired or not valid"
      assert has_element?(view, "#enroll-form")

      secret = shown_secret(view)

      assert {:error, {:redirect, %{to: "/sign-in"}}} =
               view
               |> form("#enroll-form",
                 enroll: %{password: @new_password, totp_code: totp(secret, 0)}
               )
               |> render_submit()

      signed_in = sign_in_as(ctx.email, @new_password, totp(secret, 1))
      assert redirected_to(signed_in) == "/"
    end
  end

  describe "operators/FR-015/S2" do
    @describetag scenario: "operators/FR-015/S2"

    @tag subject: "operators/FR-015/S2/a-session-from-before-the-enable-ends"
    test "a session from before the enable ends with it" do
      operator = enrolled_operator()
      conn = sign_in(build_conn(), operator)
      assert conn |> get("/") |> html_response(200) =~ to_string(operator.email)

      {:ok, _line} = Commands.enable(to_string(operator.email))

      assert conn |> get("/") |> redirected_to() == "/sign-in"
    end

    @tag subject: "operators/FR-015/S2/the-old-password-and-authenticator-sign-nobody"
    test "the old password and authenticator sign nobody in after the enable", ctx do
      old_code =
        NimbleTOTP.verification_code(secret_for(ctx.email), time: System.os_time(:second) + 30)

      posted = sign_in_as(ctx.email, password(), old_code)

      assert redirected_to(posted) == "/sign-in"
      assert posted |> recycle() |> get("/") |> redirected_to() == "/sign-in"
    end

    @tag subject: "operators/FR-015/S2/the-old-authenticator-stays-dead-after-the"
    test "the old authenticator stays dead after the new one is enrolled", ctx do
      {:ok, view, _html} = live(build_conn(), ctx.path)
      secret = shown_secret(view)

      view
      |> form("#enroll-form", enroll: %{password: @new_password, totp_code: totp(secret, 0)})
      |> render_submit()

      old_code =
        NimbleTOTP.verification_code(secret_for(ctx.email), time: System.os_time(:second) + 30)

      assert sign_in_as(ctx.email, @new_password, old_code) |> redirected_to() == "/sign-in"
      assert sign_in_as(ctx.email, password(), totp(secret, 1)) |> redirected_to() == "/sign-in"
    end
  end
end
