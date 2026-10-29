defmodule Lagrange.Accounts.User.Preparations.NotOperatorAccount do
  @moduledoc """
  Keeps an operator's studio account out of every customer way in: password,
  token and remember-me sign-ins, and the password reset lookup. The account
  is simply not found, exactly as for an unknown address.

  `get_by_subject` is left alone on purpose: the studio account signs in by
  the operator handoff, and its session resolves through that read.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  require Ash.Query

  @impl true
  def prepare(query, _opts, _context), do: Ash.Query.filter(query, is_nil(operator_id))
end
