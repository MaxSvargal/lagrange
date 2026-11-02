defmodule MyAppWeb.InvitationHTML do
  use MyAppWeb, :html

  def show(assigns) do
    ~H"""
    <main data-generated="invitation" style="max-width:32rem;margin:3rem auto;padding:0 1rem">
      <%= case @state do %>
        <% :join -> %>
          <h1>Join {@invitation.organization.name}</h1>
          <form id="join" method="post" action={"/invitations/#{@token}"}>
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <button type="submit">Join</button>
          </form>
        <% :open -> %>
          <h1>Join {@invitation.organization.name}</h1>
          <p>Create an account or sign in to accept the invitation.</p>
          <p><a href="/sign-up">Sign up</a> or <a href="/sign-in">Sign in</a></p>
        <% :expired -> %>
          <h1>This invitation expired</h1>
          <p>Ask whoever invited you to send a new one.</p>
        <% :used -> %>
          <h1>This invitation was already used</h1>
          <p>Ask whoever invited you to send a new one.</p>
        <% _invalid -> %>
          <h1>This invitation link is not valid</h1>
          <p>Ask whoever invited you to send a new one.</p>
      <% end %>
    </main>
    """
  end
end
