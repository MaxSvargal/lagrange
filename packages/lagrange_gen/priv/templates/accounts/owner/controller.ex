defmodule MyAppWeb.OwnerAccountsController do
  @moduledoc "The owner's list of accounts, where they set a person's password."

  use MyAppWeb, :controller

  alias MyApp.Accounts.{Notices, Passwords}

  def index(conn, _params), do: page(conn, nil, nil, [])

  def password(conn, %{"id" => id} = params) do
    case Passwords.set(id, to_string(params["password"])) do
      {:ok, user} ->
        MyAppWeb.AuthController.disconnect(user)
        page(conn, notice(user, Notices.password_set(user)), nil, [])

      {:error, error} ->
        if password?(error),
          do:
            conn
            |> put_status(:unprocessable_entity)
            |> page(nil, id, ["Choose a password of at least 8 characters."]),
          else: conn |> put_status(:not_found) |> page("That account no longer exists.", nil, [])
    end
  end

  defp password?(%{errors: errors}) when is_list(errors),
    do: Enum.any?(errors, &(Map.get(&1, :field) == :password))

  defp password?(_error), do: false

  defp page(conn, notice, failed, errors),
    do:
      render(conn, :index,
        users: Passwords.accounts(),
        notice: notice,
        failed: failed,
        errors: errors
      )

  defp notice(user, :sent), do: "Password set for #{user.email}, who was told by mail."

  defp notice(user, :not_sent),
    do:
      "Password set for #{user.email}. No mail is set up, so pass the new password on to them yourself."
end
