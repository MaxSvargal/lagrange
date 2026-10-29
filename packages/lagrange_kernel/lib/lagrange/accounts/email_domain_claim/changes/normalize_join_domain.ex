defmodule Lagrange.Accounts.EmailDomainClaim.Changes.NormalizeJoinDomain do
  @moduledoc """
  Stores a domain the way it will be compared: trimmed, lower-cased, without a
  leading `@` or a trailing dot. Normalised once on write, as a hostname is.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    case Ash.Changeset.get_attribute(changeset, :domain) do
      nil -> changeset
      domain -> Ash.Changeset.force_change_attribute(changeset, :domain, normalize(domain))
    end
  end

  @doc "The stored form of a domain a person typed."
  @spec normalize(String.t() | Ash.CiString.t()) :: String.t()
  def normalize(domain) do
    domain
    |> to_string()
    |> String.trim()
    |> String.trim_leading("@")
    |> String.trim_trailing(".")
    |> String.downcase()
  end
end
