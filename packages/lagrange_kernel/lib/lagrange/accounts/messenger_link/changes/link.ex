defmodule Lagrange.Accounts.MessengerLink.Changes.Link do
  @moduledoc """
  Spends the token and records the chat (`accounts/FR-040`), then switches the
  product's urgent subjects on for the channel in each of the person's
  organizations, leaving any answer the person already gave
  (`accounts/FR-045`). The urgent subjects now on are in
  `__metadata__.urgent_subjects`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.MessengerLink
  alias Lagrange.Product.Declaration

  @impl true
  def change(changeset, _opts, _context) do
    if valid_token?(changeset.data, Ash.Changeset.get_argument(changeset, :token)) do
      changeset
      |> Ash.Changeset.force_change_attributes(%{
        address: Ash.Changeset.get_argument(changeset, :address),
        linked_at: DateTime.utc_now(),
        token_hash: nil,
        token_expires_at: nil,
        disabled_at: nil,
        disabled_reason: nil
      })
      |> Ash.Changeset.after_action(&switch_on_urgent/2)
    else
      Ash.Changeset.add_error(changeset, field: :token, message: "has expired")
    end
  end

  defp valid_token?(%{token_hash: hash, token_expires_at: %DateTime{} = expires_at}, token)
       when is_binary(hash) and is_binary(token) do
    Plug.Crypto.secure_compare(hash, MessengerLink.hash_token(token)) and
      DateTime.after?(expires_at, DateTime.utc_now())
  end

  defp valid_token?(_link, _token), do: false

  defp switch_on_urgent(_changeset, link) do
    with {:ok, memberships} <-
           Lagrange.Accounts.memberships_for_user(link.user_id, authorize?: false) do
      inputs =
        for membership <- memberships, subject <- Declaration.urgent_subjects() do
          %{
            user_id: link.user_id,
            tenant_id: membership.tenant_id,
            subject: subject,
            channel: link.channel
          }
        end

      %Ash.BulkResult{status: :success, records: records} =
        Ash.bulk_create(
          inputs,
          Lagrange.Accounts.NotificationPreference,
          :switch_on_unless_answered,
          authorize?: false,
          return_records?: true,
          return_errors?: true,
          stop_on_error?: true
        )

      on = for %{enabled: true, subject: subject} <- records || [], uniq: true, do: subject
      {:ok, Ash.Resource.put_metadata(link, :urgent_subjects, on)}
    end
  end
end
