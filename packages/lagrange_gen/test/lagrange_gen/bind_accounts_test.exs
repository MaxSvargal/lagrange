defmodule LagrangeGen.BindAccountsTest do
  @moduledoc "`lagrange_gen.bind.accounts` binds drawn sign-in and sign-up forms to the accounts (`platform/FR-312`)."
  use ExUnit.Case, async: true

  import Igniter.Test

  alias LagrangeGen.Bind
  alias LagrangeGen.Bind.Accounts

  @template "lib/test_web/components/design/sign_in/main.html.heex"
  @html "lib/test_web/controllers/auth_html.ex"
  @controller "lib/test_web/controllers/auth_controller.ex"
  @user "lib/test/accounts/user.ex"

  @tabs ~S(<nav class="tabs"><a href="#in" class="tab tab-active">Sign in</a><a href="#up" class="tab">Create account</a></nav>)

  @drawn ~s"""
  <main class="card">
    #{@tabs}
    <h1 class="text-2xl">Welcome back</h1>
    <form id="in" class="grid gap-2" action="#">
      <label>Email <input type="email" class="input" /></label>
      <label>Password <input type="password" class="input" /></label>
      <button class="btn">Sign in</button>
    </form>
    <form id="up" class="grid gap-2" action="#">
      <label>Name <input type="text" class="input" /></label>
      <label>Email <input type="email" class="input" /></label>
      <label>Password <input type="password" class="input" /></label>
      <button class="btn">Create account</button>
    </form>
    <p class="muted">We never share your email.</p>
  </main>
  """

  defp generated(name) do
    "../../priv/templates/accounts/#{name}"
    |> Path.expand(__DIR__)
    |> File.read!()
    |> String.replace("MyApp", "Test")
    |> String.replace("my_app", "test")
  end

  defp project do
    test_project(
      files: %{
        @template => @drawn,
        @html => generated("auth_html.ex"),
        @controller => generated("auth_controller.ex"),
        @user => generated("user.ex")
      }
    )
    |> Igniter.compose_task("lagrange_gen.bind.accounts", ["--template", @template])
  end

  defp content(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  defp render(template, assigns) do
    template
    |> Phoenix.LiveView.TagEngine.compile(
      line: 1,
      file: "drawn.html.heex",
      caller: __ENV__,
      tag_handler: Phoenix.LiveView.HTMLEngine
    )
    |> Code.eval_quoted(assigns: assigns)
    |> elem(0)
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  @tag scenario: "platform/FR-312/S1"
  test "the drawn tabs sign in and sign up, the name registered, the layout kept" do
    igniter = project()
    page = content(igniter, @template)
    [sign_in, sign_up] = Bind.forms(page)

    assert sign_in.text =~ ~s(method="post" action="/sign-in")
    assert sign_up.text =~ ~s(method="post" action="/sign-up")
    assert Enum.map(sign_up.controls, & &1.name) -- ["_csrf_token"] == ~w(name email password)
    assert Enum.map(sign_in.controls, & &1.name) -- ["_csrf_token"] == ~w(email password)
    assert page =~ @tabs
    assert page =~ ~s(<h1 class="text-2xl">Welcome back</h1>)
    assert page =~ ~s(<p class="muted">We never share your email.</p>)

    html = content(igniter, @html)
    assert html =~ "<TestWeb.Components.Design.main_sign_in {assigns} form={:sign_in} />"
    assert html =~ "<TestWeb.Components.Design.main_sign_in {assigns} form={:sign_up} />"
    assert html =~ "def sign_out(assigns)"

    assert content(igniter, @controller) =~
             ~s|params \|> Map.take(["name"]) \|> Map.merge(%{"email" => email, "password" => password})|

    user = content(igniter, @user)
    assert user =~ "attribute :name, :string, public?: true"

    assert user =~
             ~s(description "Register a new user with an email and password."\n      accept [:name]\n)

    assert Enum.any?(igniter.tasks, &match?({"ash.codegen", [_name]}, &1))
    assert_has_notice(igniter, &(&1 =~ "Name is registered as name"))
    for path <- [@html, @controller, @user], do: Code.string_to_quoted!(content(igniter, path))

    rendered = render(page, %{form: :sign_up, errors: [], email: ""})
    refute rendered =~ ~s(data-generated="errors")
    assert rendered =~ ~s(name="_csrf_token")
  end

  @tag scenario: "platform/FR-312/S2"
  test "a wrong password shows the accounts' refusal on the drawn page with the email kept" do
    page = content(project(), @template)
    refusal = "That email and password do not match."

    rendered = render(page, %{form: :sign_in, errors: [refusal], email: "ada@example.com"})

    [before_sign_in, after_sign_in] =
      String.split(rendered, ~s(<form method="post" action="/sign-in"), parts: 2)

    assert before_sign_in =~ refusal
    refute after_sign_in =~ refusal
    assert after_sign_in =~ ~s(value="ada@example.com")
  end

  test "a template without an email and a password binds nothing" do
    assert {:error, issue} = Accounts.bind(~s(<form><input name="q" /></form>\n))
    assert issue =~ "no form with an email and a password"
  end

  test "a sign-in form with a remember-me box stays sign-in and registers nothing" do
    drawn = ~s"""
    <form>
      <label>Email <input type="email" /></label>
      <label>Password <input type="password" /></label>
      <label><input type="checkbox" name="remember" /> Remember me</label>
    </form>
    """

    assert {:ok, _bound, %{sign_in: 1, sign_up: nil, fields: []}, []} = Accounts.bind(drawn)
  end

  test "sign-up fields get safe names and the account's own attributes are refused" do
    drawn = ~s"""
    <form>
      <label>Straße & Nr. <input type="text" name="user[full name]" /></label>
      <label>Role <input type="text" name="role" /></label>
      <label>Email <input type="email" /></label>
      <label>Password <input type="password" /></label>
    </form>
    """

    assert {:ok, _bound, %{sign_up: 1, fields: [field]}, notices} = Accounts.bind(drawn)
    assert field =~ ~r/\A[a-z][a-z0-9_]*\z/
    assert Enum.any?(notices, &(&1 =~ "role is the account's own"))
  end

  test "binding twice changes nothing more" do
    {:ok, once, _found, _notices} = Accounts.bind(@drawn)
    {:ok, twice, _found, _notices} = Accounts.bind(once)
    assert twice == once
  end
end
