defmodule Axonn.Accounts.Notification do
  @moduledoc """
  The one place that answers "who wants to be told about this?".

  Every sender and worker must get the same answer. Absence and off mean the
  same thing, so the read itself carries the rule: `:enabled_for` filters on
  `enabled == true`.

  `authorize?: false`: a worker has no actor, and the question is "whom did
  the platform promise to tell". Nothing here is reachable from a surface.

  Recipients are resolved at send time, not when the job was made, so a person
  who turns a switch off in between is not mailed. Job args hold ids, not
  addresses.

  Enabled rows are intersected with the organization's current grants, since a
  preference row outlives its membership; otherwise a withdrawn person would
  keep receiving the organization's mail.

  A subject the product does not declare has no recipients; the skip is
  logged once per boot with its value (`platform/FR-035/S3`).
  """
  require Logger

  alias Axonn.Accounts.User

  @type subject :: atom()

  @doc """
  Every user to mail about `subject` in `tenant_id`.

  `subject_ref` is what the subject is about, as its sender names it (a
  project id for the builder's subjects), or `nil` for a subject that is not
  about one thing (`:member_joined`).

  ## Options

    * `:except` — user ids to leave out even when they asked to be told, such
      as the person who just joined.
  """
  @spec recipients(Ash.UUID.t(), subject(), Ash.UUID.t() | nil, keyword()) :: [User.t()]
  def recipients(tenant_id, subject, subject_ref, opts \\ []) do
    if subject in Axonn.Product.Declaration.subject_names() do
      declared_recipients(tenant_id, subject, subject_ref, opts)
    else
      skip_once(subject)
      []
    end
  end

  defp skip_once(subject) do
    key = {__MODULE__, :skipped, subject}

    if :persistent_term.get(key, false) == false do
      :persistent_term.put(key, true)
      Logger.warning("notification subject #{inspect(subject)} is not declared; skipped")
    end
  end

  defp declared_recipients(tenant_id, subject, subject_ref, opts) do
    excluded = opts |> Keyword.get(:except, []) |> List.wrap() |> MapSet.new()

    with {:ok, preferences} <- enabled_preferences(tenant_id, subject, subject_ref),
         {:ok, members} <- member_ids(tenant_id) do
      preferences
      |> Enum.filter(fn preference ->
        MapSet.member?(members, preference.user_id) and
          not MapSet.member?(excluded, preference.user_id)
      end)
      |> Enum.map(& &1.user)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq_by(& &1.id)
    else
      {:error, reason} ->
        # Nobody rather than everybody, and nobody rather than a raise:
        # notifying must not mail people it failed to ask, nor undo the thing
        # it notifies about.
        Logger.warning(
          "notification recipients for #{inspect(subject)} in #{tenant_id} " <>
            "could not be read: #{inspect(reason)}"
        )

        []
    end
  end

  defp enabled_preferences(tenant_id, subject, subject_ref) do
    Axonn.Accounts.notification_recipients_for(tenant_id, subject, subject_ref,
      authorize?: false,
      load: [:user]
    )
  end

  # The platform's own read of an organization's grants, unauthorized as in
  # `Axonn.Accounts.TenantLifecycle`.
  defp member_ids(tenant_id) do
    case Axonn.Accounts.memberships_in(tenant_id, authorize?: false) do
      {:ok, memberships} -> {:ok, MapSet.new(memberships, & &1.user_id)}
      {:error, reason} -> {:error, reason}
    end
  end
end
