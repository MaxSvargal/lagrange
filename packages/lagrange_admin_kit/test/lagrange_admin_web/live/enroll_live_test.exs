defmodule LagrangeAdminWeb.EnrollLiveTest do
  use LagrangeAdminKit.ConnCase, async: true

  # guards: operators/FR-002 operators/FR-004 operators/FR-006

  import Phoenix.LiveViewTest

  alias Lagrange.Operators.Commands

  alias Lagrange.Test.SoftAuthenticator

  @password "a long enough operator password"

  setup do
    email = "enroll-#{System.unique_integer([:positive])}@example.test"
    {:ok, line} = Commands.create(email)
    [link] = Regex.run(~r{https?://\S+}, line)
    %{"token" => token} = link |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()

    %{email: email, path: "/enroll?" <> URI.encode_query(%{"token" => token})}
  end

  defp shown_secret(view) do
    [_all, base32] =
      Regex.run(~r{>\s*([A-Z2-7]+)\s*<}, view |> element("#totp-secret") |> render())

    Base.decode32!(base32, padding: false)
  end

  defp code(secret, offset \\ 0),
    do: NimbleTOTP.verification_code(secret, time: System.os_time(:second) + offset * 30)

  @tag subject: "LagrangeAdminWeb.EnrollLive/enrolls-signs-in-with-password-and-code"
  test "enrolls, signs in with password and code, and signs out", %{conn: conn} = ctx do
    {:ok, view, html} = live(conn, ctx.path)
    assert html =~ ctx.email
    assert has_element?(view, "#totp-qr svg")

    secret = shown_secret(view)

    # A wrong code keeps the page, the secret and the link.
    html =
      view
      |> form("#enroll-form", enroll: %{password: @password, totp_code: "000000"})
      |> render_submit()

    assert html =~ "is not valid"
    assert has_element?(view, "#totp-secret")

    assert {:error, {:redirect, %{to: "/sign-in"}}} =
             enrolled =
             view
             |> form("#enroll-form", enroll: %{password: @password, totp_code: code(secret)})
             |> render_submit()

    # The sign-in page says the setup is done.
    {:ok, sign_in_page} = follow_redirect(enrolled, build_conn())
    assert html_response(sign_in_page, 200) =~ "You are set up"

    # The link is spent.
    {:ok, _view, html} = live(build_conn(), ctx.path)
    assert html =~ "used, expired or not valid"

    signed_in =
      post(build_conn(), "/auth/operator/password/sign_in", %{
        "operator" => %{
          "email" => ctx.email,
          "password" => @password,
          "totp_code" => code(secret, 1)
        }
      })

    assert redirected_to(signed_in) == "/"
    home = signed_in |> recycle() |> get("/")
    assert html_response(home, 200) =~ "Signed in as #{ctx.email}"

    # The audit log holds the enrollment and the sign-in.
    {:ok, _audit, html} = home |> recycle() |> live("/audit")
    [rows] = Regex.run(~r{<tbody.*?</tbody>}s, html)
    assert rows =~ "enroll"
    assert rows =~ "sign_in"

    signed_out = home |> recycle() |> delete("/sign-out")
    assert redirected_to(signed_out) == "/sign-in"
    # The old cookie's token is revoked, not only forgotten.
    assert home |> recycle() |> get("/") |> redirected_to() == "/sign-in"
  end

  @tag subject: "LagrangeAdminWeb.EnrollLive/a-wrong-code-at-sign-in-creates"
  test "a wrong code at sign-in creates no session", %{conn: conn} = ctx do
    {:ok, view, _html} = live(conn, ctx.path)

    secret = shown_secret(view)

    view
    |> form("#enroll-form", enroll: %{password: @password, totp_code: code(secret)})
    |> render_submit()

    posted =
      post(build_conn(), "/auth/operator/password/sign_in", %{
        "operator" => %{"email" => ctx.email, "password" => @password, "totp_code" => "000000"}
      })

    assert redirected_to(posted) == "/sign-in"
    assert posted |> recycle() |> get("/") |> redirected_to() == "/sign-in"
  end

  @tag subject: "LagrangeAdminWeb.EnrollLive/with-password-sign-in-off-enrolls-with"
  test "with password sign-in off, enrolls with a passkey and spends the link",
       %{conn: conn} = ctx do
    with_config(:lagrange_platform, operator_password_auth?: false)

    {:ok, view, _html} = live(conn, ctx.path)
    refute has_element?(view, "#enroll-form")

    view |> element("#enroll-passkey") |> render_click()

    assert_push_event(view, "passkey:create", %{
      "challengeId" => challenge_id,
      "publicKey" => public_key
    })

    assert public_key["authenticatorSelection"]["userVerification"] == "required"

    {:ok, rp} = Lagrange.Passkeys.relying_party(:admin)

    soft =
      SoftAuthenticator.new(user_handle: public_key["user"]["id"] |> SoftAuthenticator.unb64())

    credential =
      SoftAuthenticator.attestation(soft, SoftAuthenticator.unb64(public_key["challenge"]),
        origin: rp.origin,
        rp_id: rp.id
      )

    assert {:error, {:redirect, %{to: "/sign-in"}}} =
             render_hook(view, "passkey:created", %{
               "challengeId" => challenge_id,
               "credential" => credential
             })

    {:ok, _view, html} = live(conn, ctx.path)
    assert html =~ "used, expired or not valid"
  end

  @tag subject: "LagrangeAdminWeb.EnrollLive/a-passkey-the-browser-does-not-create"
  test "a passkey the browser does not create keeps the link", %{conn: conn} = ctx do
    {:ok, view, _html} = live(conn, ctx.path)
    view |> element("#enroll-passkey") |> render_click()
    assert_push_event(view, "passkey:create", _options)

    assert render_hook(view, "passkey:failed", %{"name" => "NotAllowedError"}) =~
             "No passkey was created"

    assert has_element?(view, "#enroll-form")
  end

  @tag subject: "LagrangeAdminWeb.EnrollLive/a-forged-token-shows-the-dead-link"
  test "a forged token shows the dead-link message", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/enroll?token=not-a-token")
    assert html =~ "used, expired or not valid"
    refute html =~ "totp-secret"
  end

  @tag subject: "LagrangeAdminWeb.EnrollLive/the-sign-in-page-offers-the-code"
  test "the sign-in page offers the code field with the flag on", %{conn: conn} do
    html = conn |> get("/sign-in") |> html_response(200)
    assert html =~ ~s|name="operator[totp_code]"|
    assert html =~ ~s|type="password"|
  end
end
