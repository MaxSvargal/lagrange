defmodule MyApp.Accounts.Claim do
  @moduledoc "Gives a person who signs in the rows they wrote as a visitor."

  # template: if resources?
  require Ash.Query

  @resources [MY_APP_RESOURCES]

  def claim(visitor_id, %{id: user_id}) when is_binary(visitor_id) do
    for resource <- @resources do
      resource
      |> Ash.Query.filter(visitor_id == ^visitor_id and is_nil(user_id))
      |> Ash.bulk_update!(:claim, %{user_id: user_id},
        strategy: [:atomic, :stream],
        authorize?: false,
        return_errors?: true
      )
    end

    :ok
  end

  # template: end
  def claim(_visitor_id, _user), do: :ok
end
