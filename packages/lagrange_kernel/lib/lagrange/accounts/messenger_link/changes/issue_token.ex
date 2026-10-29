defmodule Lagrange.Accounts.MessengerLink.Changes.IssueToken do
  @moduledoc "Stores a fresh token's hash and expiry, and returns the token once (`accounts/FR-040`)."
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.MessengerLink

  @impl true
  def change(changeset, opts, _context) do
    token = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
    expires_at = DateTime.add(DateTime.utc_now(), Keyword.fetch!(opts, :lifetime), :second)

    changeset
    |> Ash.Changeset.force_change_attribute(:token_hash, MessengerLink.hash_token(token))
    |> Ash.Changeset.force_change_attribute(:token_expires_at, expires_at)
    |> Ash.Changeset.after_action(fn _changeset, link ->
      {:ok, Ash.Resource.put_metadata(link, :token, token)}
    end)
  end
end
