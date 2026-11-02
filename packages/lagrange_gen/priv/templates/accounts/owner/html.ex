defmodule MyAppWeb.OwnerAccountsHTML do
  use MyAppWeb, :html

  def index(assigns) do
    ~H"""
    <main data-generated="owner-accounts" style="max-width:56rem;margin:2rem auto;padding:0 1rem">
      <h1>Accounts</h1>
      <p :if={@notice} data-generated="notice">{@notice}</p>
      <p :if={@users == []}>Nobody has signed up yet.</p>
      <table :if={@users != []}>
        <thead>
          <tr><th>Email</th><th>New password</th></tr>
        </thead>
        <tbody>
          <tr :for={user <- @users} id={"account-#{user.id}"}>
            <td>{user.email}</td>
            <td>
              <div :if={@failed == user.id} data-generated="errors" style="color:#b91c1c">
                <p :for={message <- @errors}>{message}</p>
              </div>
              <form method="post" action={"/owner/accounts/#{user.id}/password"} style="display:flex;gap:.5rem">
                <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
                <label for={"password-#{user.id}"}>New password</label>
                <input id={"password-#{user.id}"} type="password" name="password" autocomplete="new-password" />
                <button type="submit">Set password</button>
              </form>
            </td>
          </tr>
        </tbody>
      </table>
    </main>
    """
  end
end
