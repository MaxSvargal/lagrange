defmodule MyApp.Accounts.Checks.Role do
  @moduledoc "The actor's role in the tenant organization may run the operation."

  use Ash.Policy.SimpleCheck

  @impl true
  def describe(opts), do: "the actor's role may run #{opts[:operation]}"

  @impl true
  def match?(%{id: user_id}, %{subject: %{tenant: organization}}, opts)
      when is_binary(organization) do
    case MyApp.Accounts.Teams.role(user_id, organization) do
      nil -> false
      role -> MyApp.Accounts.Roles.allowed?(role, opts[:operation])
    end
  end

  def match?(_actor, _context, _opts), do: false
end
