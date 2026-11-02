defmodule MyAppWeb.MemberController do
  use MyAppWeb, :controller

  alias MyApp.Accounts.Teams

  def index(conn, _params), do: member(conn, &page(&1, &2, []))

  def invite(conn, params) do
    member(conn, fn conn, who ->
      email = String.trim(to_string(params["email"]))

      case Teams.invite(who.user, who.organization_id, email, to_string(params["role"])) do
        {:ok, token} ->
          page(conn, who, [], %{
            email: email,
            link: MyAppWeb.Endpoint.url() <> "/invitations/" <> token
          })

        {:error, message} ->
          page(conn, who, [message])
      end
    end)
  end

  def role(conn, %{"id" => id} = params) do
    member(conn, fn conn, who ->
      case Teams.change_role(who.user, who.organization_id, id, to_string(params["role"])) do
        {:ok, _membership} -> redirect(conn, to: "/members")
        {:error, message} when is_binary(message) -> page(conn, who, [message])
        {:error, _error} -> page(conn, who, ["This could not be saved. Please try again."])
      end
    end)
  end

  def leave(conn, %{"id" => id}) do
    member(conn, fn conn, who ->
      case Teams.leave(who.user, who.organization_id, id) do
        :ok -> conn |> delete_session(:organization_id) |> redirect(to: "/")
        {:error, message} when is_binary(message) -> page(conn, who, [message])
        {:error, _error} -> page(conn, who, ["This could not be saved. Please try again."])
      end
    end)
  end

  defp page(conn, who, errors, invited \\ nil) do
    manager? = who.role in ["owner", "admin"]

    render(conn, :index,
      who: who,
      members: Teams.members(who.organization_id),
      invitations: if(manager?, do: Teams.invitations(who.organization_id), else: []),
      manager?: manager?,
      roles:
        if(who.role == "owner",
          do: MyApp.Accounts.Roles.names(),
          else: MyApp.Accounts.Roles.names() -- ["owner"]
        ),
      invited: invited,
      errors: errors
    )
  end

  defp member(conn, act) do
    case conn.assigns.who do
      %{user: %{}, organization_id: organization} = who when is_binary(organization) ->
        act.(conn, who)

      _visitor ->
        redirect(conn, to: "/sign-in")
    end
  end
end
