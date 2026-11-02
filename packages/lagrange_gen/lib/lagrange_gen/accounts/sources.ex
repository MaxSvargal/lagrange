defmodule LagrangeGen.Accounts.Sources do
  @moduledoc """
  What `LagrangeGen.Accounts` writes into an application people sign in to that a
  plan decides, and what it adds to the files already there, spelled for an
  application named `my_app`. The rest are plain templates.
  """

  @doc "The accounts domain, naming `resources`."
  def domain(resources) do
    template("accounts/domain.ex")
    |> String.replace(
      "    MY_APP_RESOURCES",
      Enum.map_join(resources, "\n", &"    resource MyApp.Accounts.#{&1}")
    )
  end

  @doc "The module that gives a person what they wrote as a visitor, for `resources`."
  def claim(resources) do
    template("accounts/claim.ex", resources?: resources != [])
    |> String.replace("MY_APP_RESOURCES", Enum.map_join(resources, ", ", &"MyApp.Content.#{&1}"))
  end

  def guide(:accounts) do
    """

    ## Accounts

    People sign up, in and out at `/sign-up`, `/sign-in` and `/sign-out`
    (`MyAppWeb.AuthController`). Who sent a request is `MyAppWeb.Who`: the
    router assigns it as `conn.assigns.who` and each LiveView as
    `socket.assigns.who`, with `who.user` set once someone is signed in. An
    entity scoped to an account carries a `user_id` and its policies read
    only the actor's rows: pass `actor: who.user` to every read and write,
    and never take a user id from a parameter or an event.
    """
  end

  def guide(:organizations) do
    """

    ## Organizations

    An entity scoped to an organization is multitenant on `organization_id`.
    Every read and write of it passes
    `actor: who.user, tenant: who.organization_id`; the policies check the
    actor belongs to that organization and that their role may run the
    operation (`MyApp.Accounts.Roles`). Never pass `authorize?: false`, read
    without a tenant, or query its table with Ecto. The probe signs in as a
    second organization and names any read that returns another
    organization's rows, but it cannot reach a custom page loader, so keep
    every loader on the same scoped reads. Members, invitations and roles
    live at `/organizations` and `/members`.
    """
  end

  def nav(organizations?) do
    links =
      if organizations?,
        do: ~s(\n  <a href="/organizations">Organizations</a>\n  <a href="/members">Members</a>),
        else: ""

    """
    <nav data-generated="account" :if={assigns[:who] && @who.user} style="display:flex;gap:1rem;justify-content:flex-end;padding:.5rem 1rem;font-size:.875rem">
      <span>{@who.user.email}</span>#{links}
      <form data-generated="sign-out" method="post" action="/sign-out" style="margin:0">
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <button type="submit">Sign out</button>
      </form>
    </nav>
    <nav data-generated="sign-in" :if={!(assigns[:who] && @who.user)} style="display:flex;gap:1rem;justify-content:flex-end;padding:.5rem 1rem;font-size:.875rem">
      <a href="/sign-in">Sign in</a>
      <a href="/sign-up">Sign up</a>
    </nav>\
    """
  end

  def routes do
    """
      scope "/", MyAppWeb do
        pipe_through :browser

        get "/sign-up", AuthController, :new_account
        post "/sign-up", AuthController, :sign_up
        get "/sign-in", AuthController, :new_session
        post "/sign-in", AuthController, :sign_in
        post "/sign-out", AuthController, :sign_out
        get "/sign-out", AuthController, :sign_out
      end

    """
  end

  defp template(path, flags \\ []), do: LagrangeGen.Template.read(:lagrange_gen, path, flags)
end
