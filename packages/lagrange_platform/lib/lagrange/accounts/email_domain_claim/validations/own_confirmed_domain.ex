defmodule Lagrange.Accounts.EmailDomainClaim.Validations.OwnConfirmedDomain do
  @moduledoc """
  A member may claim only the domain of their own confirmed address, compared
  for exact equality (a suffix match would admit `evil-example.com` for
  `example.com`).

  A validation rather than a policy, so it holds under `authorize?: false`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Accounts.User

  @impl true
  def validate(changeset, _opts, %{actor: %User{} = actor}) do
    domain = changeset |> Ash.Changeset.get_attribute(:domain) |> to_string()

    cond do
      is_nil(actor.confirmed_at) ->
        {:error, field: :domain, message: "confirm your email address before claiming #{domain}"}

      email_domain(actor) != domain ->
        {:error, field: :domain, message: "#{domain} is not the domain of your email address"}

      true ->
        :ok
    end
  end

  def validate(_changeset, _opts, _context),
    do: {:error, field: :domain, message: "a domain is claimed by a member"}

  defp email_domain(%User{email: email}) do
    email
    |> to_string()
    |> String.split("@")
    |> List.last()
    |> String.downcase()
  end
end
