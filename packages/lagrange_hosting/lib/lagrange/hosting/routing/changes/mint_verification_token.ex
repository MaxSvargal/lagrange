defmodule Lagrange.Hosting.Routing.Changes.MintVerificationToken do
  @moduledoc """
  Mints the TXT challenge secret for a tenant-supplied hostname.

  Minted per registration, not per tenant or hostname: a released hostname is
  deleted rather than tombstoned, so a re-attached hostname gets a new row and
  a new token, and no challenge record a prior tenant left in the zone can
  verify the tenant that attaches next.

  Only `kind: :custom` gets one — a derived hostname is never verified, since
  the platform minted the name and owns the zone. `nil` lets `verified_at`
  distinguish "never needed verifying" from "verified".

  The token is 256 bits from the CSPRNG, base64url-encoded without padding.
  """
  use Ash.Resource.Change

  @token_bytes 32

  @impl true
  def change(changeset, _opts, _context) do
    case Ash.Changeset.get_attribute(changeset, :kind) do
      :custom ->
        Ash.Changeset.force_change_attribute(changeset, :verification_token, mint())

      _ ->
        changeset
    end
  end

  @doc "A fresh challenge token. Exposed so a test can assert on its shape."
  @spec mint() :: String.t()
  def mint do
    Base.url_encode64(:crypto.strong_rand_bytes(@token_bytes), padding: false)
  end
end
