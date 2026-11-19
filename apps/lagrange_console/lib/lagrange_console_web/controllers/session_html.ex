defmodule LagrangeConsoleWeb.SessionHTML do
  @moduledoc "The sign-in page."
  use LagrangeConsoleWeb, :html

  def new(assigns) do
    ~H"""
    <main class="sign-in">
      <h1>Lagrange Console</h1>
      <p :if={@error} class="error" role="alert">{@error}</p>
      <form action={~p"/sign-in"} method="post" id="operator-sign-in">
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <label>Email
        <input type="email" name="operator[email]" autocomplete="username" required autofocus /></label>
        <label>Password
        <input type="password" name="operator[password]" autocomplete="current-password" required /></label>
        <label>
          Code
          <input
            type="text"
            name="operator[totp_code]"
            inputmode="numeric"
            autocomplete="one-time-code"
            pattern="[0-9]{6}"
            maxlength="6"
            required
          />
        </label>
        <button type="submit">Sign in</button>
      </form>
    </main>
    """
  end
end
