defmodule MyAppWeb.OrganizationHTML do
  use MyAppWeb, :html

  def index(assigns) do
    ~H"""
    <main data-generated="organizations" style="max-width:40rem;margin:2rem auto;padding:0 1rem">
      <h1>Organizations</h1>
      <MyAppWeb.AuthHTML.errors errors={@errors} />
      <ul style="list-style:none;padding:0">
        <li :for={membership <- @memberships} id={"organization-#{membership.organization_id}"} style="display:flex;gap:1rem;align-items:center;padding:.5rem 0">
          <strong>{membership.organization.name}</strong>
          <span>{membership.role}</span>
          <span :if={membership.organization_id == @current}>Current</span>
          <form :if={membership.organization_id != @current} method="post" action={"/organizations/#{membership.organization_id}/switch"}>
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <button type="submit">Switch</button>
          </form>
        </li>
      </ul>
      <form id="new-organization" method="post" action="/organizations" style="display:grid;gap:.5rem;max-width:24rem">
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <label for="organization-name">Name</label>
        <input id="organization-name" name="name" />
        <button type="submit">Create organization</button>
      </form>
    </main>
    """
  end
end
