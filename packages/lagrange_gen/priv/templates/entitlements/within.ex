defmodule MyApp.Accounts.Changes.Within do
  @moduledoc """
  A create stays within the subscriber's plan limit for its rows. The count runs in the create's
  transaction with the subscriber's row locked, so two creates cannot
  both take the last place.
  """

  use Ash.Resource.Change

  require Ash.Query

  @entitlements MyApp.Billing.Entitlements

  @impl true
  def change(changeset, opts, context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      key = opts[:key] || changeset.resource |> Module.split() |> List.last()

      with subscriber when is_binary(subscriber) <- subscriber(changeset, opts, context),
           true <- Code.ensure_loaded?(@entitlements),
           {limit, plan} when is_integer(limit) <- apply(@entitlements, :limit, [subscriber, key]),
           :ok <- lock(subscriber),
           count when count >= limit <- count(changeset, opts, subscriber) do
        Ash.Changeset.add_error(
          changeset,
          apply(@entitlements, :over_limit, [subscriber, key, limit, plan])
        )
      else
        _within -> changeset
      end
    end)
  end

  defp subscriber(changeset, opts, context) do
    cond do
      attribute = opts[:subscriber] -> Ash.Changeset.get_attribute(changeset, attribute)
      is_binary(changeset.tenant) -> changeset.tenant
      match?(%{id: id} when is_binary(id), context.actor) -> context.actor.id
      true -> nil
    end
  end

  defp lock(subscriber) do
    {:ok, id} = Ecto.UUID.dump(subscriber)
    MyApp.Repo.query!("SELECT 1 FROM MY_APP_SUBSCRIBERS WHERE id = $1 FOR UPDATE", [id])
    :ok
  end

  defp count(changeset, opts, subscriber) do
    case opts[:subscriber] do
      nil ->
        query =
          if is_binary(changeset.tenant),
            do: changeset.resource,
            else: Ash.Query.filter(changeset.resource, user_id == ^subscriber)

        Ash.count!(query, tenant: changeset.tenant, authorize?: false)

      attribute ->
        changeset.resource
        |> Ash.Query.filter(^ref(attribute) == ^subscriber)
        |> Ash.count!(authorize?: false)
    end
  end
end
