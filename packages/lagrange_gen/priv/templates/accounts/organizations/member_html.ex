defmodule MyAppWeb.MemberHTML do
  use MyAppWeb, :html

  def index(assigns) do
    ~H"""
    <main data-generated="members" style="max-width:48rem;margin:2rem auto;padding:0 1rem">
      <h1>Members</h1>
      <MyAppWeb.AuthHTML.errors errors={@errors} />
      <ul style="list-style:none;padding:0">
        <li :for={membership <- @members} id={"member-#{membership.id}"} style="display:flex;gap:1rem;align-items:center;flex-wrap:wrap;padding:.5rem 0">
          <strong>{membership.user.email}</strong>
          <span>{membership.role}</span>
          <form :if={@manager?} method="post" action={"/members/#{membership.id}/role"}>
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <label for={"role-#{membership.id}"}>Role</label>
            <select id={"role-#{membership.id}"} name="role">
              <option :for={role <- @roles} value={role} selected={role == membership.role}>{role}</option>
            </select>
            <button type="submit">Change role</button>
          </form>
          <form :if={membership.user_id == @who.user.id} method="post" action={"/members/#{membership.id}/leave"}>
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <button type="submit">Leave organization</button>
          </form>
        </li>
      </ul>
      <section :if={@manager?}>
        <h2>Invite someone</h2>
        <div :if={@invited} data-generated="invitation-link">
          <p>Send this link to {@invited.email}. It works once, for 7 days.</p>
          <input readonly value={@invited.link} style="width:100%" />
        </div>
        <form id="invite" method="post" action="/members/invite" style="display:grid;gap:.5rem;max-width:24rem">
          <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
          <label for="invite-email">Email</label>
          <input id="invite-email" type="email" name="email" />
          <label for="invite-role">Role</label>
          <select id="invite-role" name="role">
            <option :for={role <- @roles} value={role} selected={role == "member"}>{role}</option>
          </select>
          <button type="submit">Invite</button>
        </form>
        <ul :if={@invitations != []} style="list-style:none;padding:0">
          <li :for={invitation <- @invitations}>
            {invitation.email} ({invitation.role}): {state(invitation)}
          </li>
        </ul>
      </section>
    </main>
    """
  end

  defp state(%{accepted_by: %{email: email}}), do: "accepted by #{email}"
  defp state(%{accepted_at: %DateTime{}}), do: "accepted"

  defp state(invitation) do
    if DateTime.compare(invitation.expires_at, LagrangeApp.Clock.now()) == :gt,
      do: "waiting",
      else: "expired"
  end
end
