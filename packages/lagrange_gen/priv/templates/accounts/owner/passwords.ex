defmodule MyApp.Accounts.Passwords do
  @moduledoc "The owner's view of accounts: each person, and a new password that ends their sessions."

  @owner [context: %{owner_area: true}]

  def accounts, do: MyApp.Accounts.User |> Ash.Query.sort(:email) |> Ash.read!(@owner)

  def set(id, password) do
    MyApp.Repo.transaction(fn ->
      with {:ok, user} <- Ash.get(MyApp.Accounts.User, id, @owner),
           {:ok, user} <-
             user
             |> Ash.Changeset.for_update(:set_password, %{password: password}, @owner)
             |> Ash.update(),
           :ok <- revoke(user) do
        user
      else
        {:error, error} -> MyApp.Repo.rollback(error)
      end
    end)
  end

  defp revoke(user) do
    MyApp.Accounts.Token
    |> Ash.bulk_update(
      :revoke_all_stored_for_subject,
      %{subject: AshAuthentication.user_to_subject(user)},
      strategy: [:atomic, :atomic_batches, :stream],
      authorize?: false,
      return_errors?: true
    )
    |> case do
      %{status: :success} -> :ok
      %{errors: errors} -> {:error, errors}
    end
  end
end
