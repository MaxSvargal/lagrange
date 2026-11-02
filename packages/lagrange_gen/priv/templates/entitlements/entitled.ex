defmodule MyApp.Accounts.Checks.Entitled do
  @moduledoc """
  The subscriber's plan grants the operation. A role
  that may not run it is left to `Checks.Role`; a plan that does not grant
  it refuses with where to change the plan.
  """

  use Ash.Policy.SimpleCheck

  @entitlements MyApp.Billing.Entitlements

  @impl true
  def describe(_opts), do: "the subscriber's plan grants the operation"

  @impl true
  def match?(actor, %{subject: subject, action: %{name: operation}}, _opts) do
    with subscriber when is_binary(subscriber) <- subscriber(actor, subject),
         true <- role_allows?(actor, subscriber, operation),
         true <- Code.ensure_loaded?(@entitlements),
         {:refused, refusal} <- apply(@entitlements, :check, [subscriber, operation]) do
      {:error, refusal}
    else
      _allowed -> true
    end
  end

  def match?(_actor, _context, _opts), do: true

  # template: if organizations?
  defp subscriber(_actor, %{tenant: organization}) when is_binary(organization), do: organization
  # template: else
  defp subscriber(%{id: user_id}, _subject) when is_binary(user_id), do: user_id
  # template: end
  defp subscriber(_actor, _subject), do: nil

  # template: if organizations?
  defp role_allows?(%{id: user_id}, organization, operation) do
    case MyApp.Accounts.Teams.role(user_id, organization) do
      nil -> false
      role -> MyApp.Accounts.Roles.allowed?(role, operation)
    end
  end

  defp role_allows?(_actor, _organization, _operation), do: false
  # template: else
  defp role_allows?(_actor, _subscriber, _operation), do: true
  # template: end
end
