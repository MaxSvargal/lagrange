defmodule Lagrange.Webhooks.Changes.GenerateSecret do
  @moduledoc """
  Sets a new signing secret and returns it once, as the result's `:secret`
  metadata (`webhooks/FR-007`); the attribute itself is sealed.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    secret = Lagrange.Webhooks.Signature.generate()

    changeset
    |> Ash.Changeset.force_change_attribute(:secret, secret)
    |> Ash.Changeset.after_action(fn _changeset, endpoint ->
      {:ok, Ash.Resource.put_metadata(endpoint, :secret, secret)}
    end)
  end
end
