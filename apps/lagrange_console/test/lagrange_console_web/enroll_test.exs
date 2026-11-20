defmodule LagrangeConsoleWeb.EnrollTest do
  use LagrangeConsoleWeb.ConnCase, async: true

  @password "a long enough operator password"

  defp enroll_path(email) do
    {:ok, line} = Lagrange.Operators.Commands.create(email)
    [link] = Regex.run(~r{https?://\S+}, line)
    %URI{path: path, query: query} = URI.parse(link)
    path <> "?" <> query
  end

  test "an operator enrolls from the link and signs in", %{conn: conn} do
    email = "enroll-#{System.unique_integer([:positive])}@example.test"
    path = enroll_path(email)
    assert String.starts_with?(path, "/enroll?token=")

    refute html_response(get(conn, path), 200) =~ "totp-secret"

    {:ok, view, html} = live(conn, path)
    assert html =~ "<svg"
    [key] = Regex.run(~r{id="totp-secret"[^>]*>([A-Z2-7]+)<}, html, capture: :all_but_first)
    secret = Base.decode32!(key, padding: false)

    assert {:error, {:redirect, %{to: "/sign-in"}}} =
             view
             |> form("#enroll", enroll: %{password: @password, totp_code: code(secret, -1)})
             |> render_submit()

    conn =
      post(build_conn(), ~p"/sign-in", %{
        "operator" => %{"email" => email, "password" => @password, "totp_code" => code(secret, 0)}
      })

    assert redirected_to(conn) == "/machines"
    assert {:ok, _view, html} = live(build_conn(), path)
    assert html =~ "enroll-dead"
  end

  test "a wrong code keeps the page and the link", %{conn: conn} do
    path = enroll_path("enroll-#{System.unique_integer([:positive])}@example.test")
    {:ok, view, _html} = live(conn, path)

    html =
      view
      |> form("#enroll", enroll: %{password: @password, totp_code: "000000"})
      |> render_submit()

    assert html =~ ~s(role="alert")
    assert html =~ "totp-secret"
  end

  test "a bad token shows a dead link", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/enroll?token=nope")
    assert html =~ "enroll-dead"
  end

  defp code(secret, step),
    do: NimbleTOTP.verification_code(secret, time: System.os_time(:second) + step * 30)
end
