defmodule MyAppWeb.AuthHTML do
  use MyAppWeb, :html

  attr :errors, :list, required: true

  def errors(assigns) do
    ~H"""
    <div data-generated="errors" :if={@errors != []} style="color:#b91c1c;margin:0 0 1rem">
      <p :for={message <- @errors}>{message}</p>
    </div>
    """
  end

  def sign_up(assigns) do
    ~H"""
    <main data-generated="auth" style="max-width:24rem;margin:3rem auto;padding:0 1rem">
      <h1>Create your account</h1>
      <.errors errors={@errors} />
      <form id="sign-up" method="post" action="/sign-up" style="display:grid;gap:.5rem">
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <label for="sign-up-email">Email</label>
        <input id="sign-up-email" type="email" name="email" value={@email} autocomplete="email" />
        <label for="sign-up-password">Password</label>
        <input id="sign-up-password" type="password" name="password" autocomplete="new-password" />
        <button type="submit">Sign up</button>
      </form>
      <p>Already have an account? <a href="/sign-in">Sign in</a></p>
    </main>
    """
  end

  def sign_in(assigns) do
    ~H"""
    <main data-generated="auth" style="max-width:24rem;margin:3rem auto;padding:0 1rem">
      <h1>Sign in</h1>
      <.errors errors={@errors} />
      <form id="sign-in" method="post" action="/sign-in" style="display:grid;gap:.5rem">
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <label for="sign-in-email">Email</label>
        <input id="sign-in-email" type="email" name="email" value={@email} autocomplete="email" />
        <label for="sign-in-password">Password</label>
        <input id="sign-in-password" type="password" name="password" autocomplete="current-password" />
        <button type="submit">Sign in</button>
      </form>
      <p>New here? <a href="/sign-up">Create an account</a></p>
    </main>
    """
  end

  def sign_out(assigns) do
    ~H"""
    <main data-generated="auth" style="max-width:24rem;margin:3rem auto;padding:0 1rem">
      <h1>Sign out</h1>
      <form id="sign-out" method="post" action="/sign-out">
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <button type="submit">Sign out</button>
      </form>
    </main>
    """
  end
end
