defmodule Lagrange.Accounts.Checks.ActorIsCustomer do
  @moduledoc """
  Passes a `%Lagrange.Accounts.User{}` that is not an operator's studio account
  (`accounts/FR-024`, `accounts/FR-029/S4`).
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "actor is a customer account"

  @impl true
  def match?(%Lagrange.Accounts.User{operator_id: nil}, _context, _opts), do: true
  def match?(_actor, _context, _opts), do: false
end
