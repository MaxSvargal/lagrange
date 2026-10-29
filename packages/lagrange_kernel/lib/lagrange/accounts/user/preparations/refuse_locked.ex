defmodule Lagrange.Accounts.User.Preparations.RefuseLocked do
  @moduledoc """
  Keeps a locked account out of every read that admits someone: password,
  token and remember-me sign-ins, and `get_by_subject`, which resolves the
  session on every request. A locked account is simply not found, so each
  strategy gives its ordinary authentication failure.

  Declared first on each action, so the filter is in the query before the
  strategy's own preparation reads it.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  require Ash.Query

  @impl true
  def prepare(query, _opts, _context), do: Ash.Query.filter(query, is_nil(sign_in_locked_at))
end
