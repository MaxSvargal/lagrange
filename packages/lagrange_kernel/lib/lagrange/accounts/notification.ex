defmodule Lagrange.Accounts.Notification do
  @moduledoc """
  The one place that answers "who wants to be told about this?".

  Every sender and worker must get the same answer. A person is told of a
  subject on every channel they turned on for it (`accounts/FR-041`). With
  no answer on email, a subject the product declares `default: true` goes by
  email and any other subject does not. A channel the release has no adapter
  for, or that the person has no enabled link on, goes by email instead
  (`accounts/FR-043`).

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

  alias Lagrange.Accounts.User
  alias Lagrange.Product.Declaration

  @type subject :: atom()

  @doc """
  Every user to tell about `subject` in `tenant_id`, on any channel.

  `subject_ref` is what the subject is about, as its sender names it (a
  project id for the builder's subjects), or `nil` for a subject that is not
  about one thing (`:member_joined`).

  ## Options

    * `:except` — user ids to leave out even when they asked to be told, such
      as the person who just joined.
  """
  @spec recipients(Ash.UUID.t(), subject(), Ash.UUID.t() | nil, keyword()) :: [User.t()]
  def recipients(tenant_id, subject, subject_ref, opts \\ []) do
    if subject in Declaration.subject_names() do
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
         {:ok, memberships} <- memberships(tenant_id, subject),
         {:ok, by_default} <- by_default(memberships, tenant_id, subject, subject_ref) do
      members = MapSet.new(memberships, & &1.user_id)

      preferences
      |> Enum.filter(&MapSet.member?(members, &1.user_id))
      |> Enum.map(& &1.user)
      |> Enum.concat(by_default)
      |> Enum.reject(&(is_nil(&1) or MapSet.member?(excluded, &1.id)))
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
    Lagrange.Accounts.notification_recipients_for(tenant_id, subject, subject_ref,
      authorize?: false,
      load: [:user]
    )
  end

  # The platform's own read of an organization's grants, unauthorized as in
  # `Lagrange.Accounts.TenantLifecycle`.
  defp memberships(tenant_id, subject) do
    load = if Declaration.default?(subject), do: [:user], else: []
    Lagrange.Accounts.memberships_in(tenant_id, authorize?: false, load: load)
  end

  defp by_default(memberships, tenant_id, subject, subject_ref) do
    if Declaration.default?(subject) do
      with {:ok, declined} <-
             Lagrange.Accounts.notification_email_declined_for(tenant_id, subject, subject_ref,
               authorize?: false
             ) do
        declined = MapSet.new(declined, & &1.user_id)
        {:ok, for(m <- memberships, not MapSet.member?(declined, m.user_id), do: m.user)}
      end
    else
      {:ok, []}
    end
  end

  @doc false
  @spec channels(Ash.UUID.t(), Ash.UUID.t(), subject(), Ash.UUID.t() | nil) ::
          [{atom(), String.t() | nil}]
  def channels(user_id, tenant_id, subject, subject_ref) do
    with {:ok, answers} <-
           Lagrange.Accounts.notification_answers_of(user_id, tenant_id, subject, subject_ref,
             authorize?: false
           ),
         {:ok, links} <- Lagrange.Accounts.messenger_links_enabled_for(user_id, authorize?: false) do
      answers = Map.new(answers, &{&1.channel, &1.enabled})
      addresses = Map.new(links, &{&1.channel, &1.address})
      available = Declaration.channel_names()
      email? = Map.get(answers, :email, Declaration.default?(subject))

      messengers =
        for {channel, true} <- answers, channel != :email do
          address = channel in available && address(channel, user_id, addresses)
          if address, do: {channel, address}, else: {:email, nil}
        end

      Enum.uniq(if(email?, do: [{:email, nil}], else: []) ++ messengers)
    else
      {:error, reason} ->
        Logger.warning(
          "notification channels for #{inspect(subject)} could not be read: #{inspect(reason)}"
        )

        [{:email, nil}]
    end
  end

  # An adapter that answers `address/1` needs no linked chat (`:in_app`);
  # a messenger's address is the person's enabled link.
  defp address(channel, user_id, links) do
    adapter = Declaration.adapter(channel)

    if adapter && Code.ensure_loaded?(adapter) && function_exported?(adapter, :address, 1) do
      case adapter.address(user_id) do
        {:ok, address} -> address
        :none -> nil
      end
    else
      Map.get(links, channel)
    end
  end
end
