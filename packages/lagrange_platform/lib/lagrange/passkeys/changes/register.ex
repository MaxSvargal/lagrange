defmodule Lagrange.Passkeys.Changes.Register do
  @moduledoc """
  Spends the `:register` challenge named by `challenge_id`, verifies `response`
  against it and fills the passkey row.

  Options: `:challenges` (the challenge resource), `:owner` (the owner
  attribute), `:relying_party` (`:studio` or `:admin`), `:user_verification`.
  The owner is the actor; with no actor (a system call), the owner the
  challenge was issued to.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, opts, context) do
    case context.actor do
      %{id: owner_id} ->
        changeset
        |> Ash.Changeset.force_change_attribute(opts[:owner], owner_id)
        |> Ash.Changeset.before_action(&verify(&1, owner_id, opts))

      _none ->
        Ash.Changeset.before_action(changeset, &verify(&1, :any, opts))
    end
  end

  defp verify(changeset, owner_id, opts) do
    case attributes(
           opts[:challenges],
           {opts[:owner], owner_id},
           Ash.Changeset.get_argument(changeset, :challenge_id),
           Ash.Changeset.get_argument(changeset, :response),
           opts
         ) do
      {:ok, attributes} ->
        Ash.Changeset.force_change_attributes(changeset, with_name(changeset, attributes))

      :error ->
        Ash.Changeset.add_error(changeset, field: :response, message: "could not be verified")
    end
  end

  @doc """
  Spends the challenge for `owner` (`{field, id | :any}`) and verifies
  `response`, returning the passkey's attributes, its owner and a default
  `name`.
  """
  @spec attributes(module(), {atom(), Ecto.UUID.t() | :any}, term(), term(), keyword()) ::
          {:ok, map()} | :error
  def attributes(challenges, owner, challenge_id, response, opts) do
    with {:ok, challenge} <-
           Lagrange.Passkeys.Challenges.spend(challenges, challenge_id, :register, owner),
         {:ok, rp} <- Lagrange.Passkeys.relying_party(opts[:relying_party]),
         {:ok, verified} <-
           Lagrange.Passkeys.verify_registration(response, challenge.challenge,
             relying_party: rp,
             user_verification: opts[:user_verification] || "preferred"
           ) do
      {owner_field, _owner_id} = owner

      {:ok,
       %{
         owner_field => Map.fetch!(challenge, owner_field),
         credential_id: verified.credential_id,
         public_key: verified.public_key,
         sign_count: verified.sign_count,
         aaguid: verified.aaguid,
         transports: verified.transports,
         backed_up?: verified.backed_up?,
         name: default_name(verified.aaguid)
       }}
    else
      _refused -> :error
    end
  end

  defp with_name(changeset, attributes) do
    case Ash.Changeset.get_attribute(changeset, :name) do
      name when is_binary(name) and name != "" -> Map.delete(attributes, :name)
      _unnamed -> attributes
    end
  end

  @doc "The authenticator's name for `aaguid`, or \"Passkey\" with today's date."
  @spec default_name(binary() | nil) :: String.t()
  def default_name(aaguid) do
    Lagrange.Passkeys.Aaguids.name(aaguid) ||
      "Passkey, " <> Calendar.strftime(Date.utc_today(), "%-d %b %Y")
  end
end
