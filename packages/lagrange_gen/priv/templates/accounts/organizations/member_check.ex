defmodule MyApp.Accounts.Checks.Member do
  @moduledoc "The actor belongs to the organization the request is for."

  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "the actor is a member of the tenant organization"

  @impl true
  def match?(%{id: user_id}, %{subject: %{tenant: organization}}, _opts)
      when is_binary(organization),
      do: MyApp.Accounts.Teams.role(user_id, organization) != nil

  def match?(_actor, _context, _opts), do: false
end
