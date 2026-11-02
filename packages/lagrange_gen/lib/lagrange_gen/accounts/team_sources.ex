defmodule LagrangeGen.Accounts.TeamSources do
  @moduledoc """
  What `LagrangeGen.Accounts` adds for an application whose people belong to
  organizations that a plan decides, spelled for an application named `my_app`.
  The rest are plain templates.
  """

  @doc "`MyApp.Accounts.Roles`, from the matrix `roles` (role => `:all` or slugs) over the `scoped` operations."
  def roles(roles, scoped) do
    matrix =
      Enum.map_join(roles, ",\n", fn
        {role, :all} -> ~s(    "#{role}" => :all)
        {role, slugs} -> ~s(    "#{role}" => #{LagrangeGen.atoms_source(slugs)})
      end)

    LagrangeGen.Template.read(:lagrange_gen, "accounts/organizations/roles.ex")
    |> String.replace("MY_APP_MATRIX", "%{\n#{matrix}\n  }")
    |> String.replace("MY_APP_SCOPED", LagrangeGen.atoms_source(scoped))
    |> String.replace("MY_APP_NAMES", roles |> Enum.map(&elem(&1, 0)) |> inspect())
  end

  def routes do
    """

        get "/organizations", OrganizationController, :index
        post "/organizations", OrganizationController, :create
        post "/organizations/:id/switch", OrganizationController, :switch
        get "/members", MemberController, :index
        post "/members/invite", MemberController, :invite
        post "/members/:id/role", MemberController, :role
        post "/members/:id/leave", MemberController, :leave
        get "/invitations/:token", InvitationController, :show
        post "/invitations/:token", InvitationController, :accept\
    """
  end
end
