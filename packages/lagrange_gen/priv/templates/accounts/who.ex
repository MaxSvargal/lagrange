defmodule MyAppWeb.Who do
  @moduledoc """
  Who sent a request: the visitor, the person signed in, and the
  organization they act in and their role there.
  """

  # template: if organizations?
  alias MyApp.Accounts.Teams

  # template: end
  defstruct visitor_id: nil, user: nil, organization_id: nil, role: nil

  def from_conn(%Plug.Conn{} = conn), do: conn |> Plug.Conn.get_session() |> from_session()

  def from_session(session) do
    case AshAuthentication.Plug.Helpers.authenticate_resource_from_session(
           MyApp.Accounts.User,
           session,
           :my_app,
           []
         ) do
      {:ok, user} ->
        %{for_user(user, session["organization_id"]) | visitor_id: session["visitor_id"]}

      :error ->
        %__MODULE__{visitor_id: session["visitor_id"]}
    end
  end

  # template: if organizations?
  def for_user(user, organization_id \\ nil) do
    case Teams.current(user, organization_id) do
      %{organization_id: organization, role: role} ->
        %__MODULE__{user: user, organization_id: organization, role: role}

      nil ->
        %__MODULE__{user: user}
    end
  end

  # template: else
  def for_user(user, _organization_id \\ nil), do: %__MODULE__{user: user}
  # template: end
end
