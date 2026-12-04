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
  @moduledoc tier: :extension
  require Logger

  alias Lagrange.Accounts.Locale
  alias Lagrange.Accounts.MailLayout
  alias Lagrange.Accounts.Notification.Channel
  alias Lagrange.Accounts.Notification.Mail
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

  # A member is told by default unless they turned the subject off on every
  # one of its default channels (`accounts/FR-092`).
  defp by_default(memberships, tenant_id, subject, subject_ref) do
    case Declaration.default_channels(subject) do
      [] ->
        {:ok, []}

      defaults ->
        with {:ok, declined} <-
               Lagrange.Accounts.notification_declined_on(
                 tenant_id,
                 subject,
                 subject_ref,
                 defaults,
                 authorize?: false
               ) do
          declined_all =
            declined
            |> Enum.group_by(& &1.user_id, & &1.channel)
            |> Enum.filter(fn {_user_id, channels} -> Enum.all?(defaults, &(&1 in channels)) end)
            |> MapSet.new(fn {user_id, _channels} -> user_id end)

          {:ok, for(m <- memberships, not MapSet.member?(declined_all, m.user_id), do: m.user)}
        end
    end
  end

  @doc """
  Tells every recipient of `subject` in `tenant_id` about `facts`, on each of
  their channels (`accounts/FR-090`).

  The recipients are `recipients/4`'s, with `opts` (`:except`). A sender with
  `readers/3` is asked once which of them may read `subject_ref`; the rest are
  told on no channel, and an answer that fails or raises tells nobody and
  logs the subject and the failure. Each one left is told in their language:
  `render/2` draws the notification once, and its mail, or one drawn from its
  title and body, goes through `Channel.deliver/3` with its title, body,
  action and case. A sender with only `deliver/2` is called per recipient, as
  before. Always returns `:ok`.
  """
  @spec notify(Ash.UUID.t(), subject(), String.t() | nil, map(), keyword()) :: :ok
  def notify(tenant_id, subject, subject_ref, facts, opts \\ []) do
    sender = Declaration.sender(subject)
    recipients = recipients(tenant_id, subject, subject_ref, opts)

    cond do
      exports?(sender, :render, 2) ->
        sender
        |> readable(recipients, tenant_id, subject, subject_ref)
        |> Enum.each(&tell(&1, sender, tenant_id, subject, subject_ref, facts))

      exports?(sender, :deliver, 2) ->
        Enum.each(recipients, &sender.deliver(&1, facts))

      true ->
        :ok
    end

    :ok
  end

  defp exports?(nil, _function, _arity), do: false

  defp exports?(module, function, arity),
    do: Code.ensure_loaded?(module) and function_exported?(module, function, arity)

  defp readable(sender, recipients, tenant_id, subject, subject_ref) do
    if exports?(sender, :readers, 3) do
      started = System.monotonic_time()
      kept = readers(sender, recipients, tenant_id, subject, subject_ref)

      :telemetry.execute(
        [:lagrange, :notification, :readers],
        %{
          duration: System.monotonic_time() - started,
          in: length(recipients),
          out: length(kept)
        },
        %{subject: subject}
      )

      kept
    else
      recipients
    end
  end

  # Nobody rather than everybody: a failed answer cannot say who may read it.
  defp readers(sender, recipients, tenant_id, subject, subject_ref) do
    answer =
      try do
        sender.readers(recipients, tenant_id, subject_ref)
      rescue
        exception -> {:error, exception}
      end

    case answer do
      {:ok, readers} ->
        ids = MapSet.new(readers, & &1.id)
        Enum.filter(recipients, &MapSet.member?(ids, &1.id))

      failure ->
        Logger.warning(
          "notification readers for #{inspect(subject)} in #{tenant_id} failed, " <>
            "nobody is told: #{inspect(failure)}"
        )

        []
    end
  end

  defp tell(%User{} = user, sender, tenant_id, subject, subject_ref, facts) do
    locale = user.locale || Locale.default()
    rendered = in_locale(locale, fn -> sender.render(user, facts) end)

    told =
      for {key, value} <- [
            action: rendered[:action],
            case: rendered[:case],
            text: rendered[:body]
          ],
          value != nil,
          do: {key, value}

    rendered
    |> Map.get_lazy(:mail, fn -> mail(user, rendered, locale) end)
    |> Channel.deliver(
      "#{subject} notification for #{user.id}",
      [
        recipient: %{
          user_id: user.id,
          tenant_id: tenant_id,
          subject: subject,
          subject_ref: subject_ref
        },
        title: rendered.title
      ] ++ told
    )
  end

  defp in_locale(locale, render) do
    previous = Locale.put_current(locale)

    try do
      Gettext.with_locale(Atom.to_string(locale), render)
    after
      if previous, do: Locale.put_current(previous), else: Process.delete(Locale)
    end
  end

  defp mail(user, rendered, locale) do
    body =
      case rendered[:body] do
        nil -> ""
        text -> "<p>" <> MailLayout.escape(text) <> "</p>"
      end

    Swoosh.Email.new()
    |> Swoosh.Email.from(Mail.from_address())
    |> Swoosh.Email.to(to_string(user.email))
    |> Swoosh.Email.subject(rendered.title)
    |> Swoosh.Email.html_body(body)
    |> Mail.put_language(locale)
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
      defaults = Declaration.default_channels(subject)

      # Per channel, the person's answer, else the subject's default
      # (`accounts/FR-092`). A channel without an address goes by email.
      for channel <- Enum.uniq(available ++ Map.keys(answers) ++ defaults),
          Map.get(answers, channel, channel in defaults) do
        route(channel, channel in available, user_id, tenant_id, addresses, subject)
      end
      |> Enum.uniq()
    else
      {:error, reason} ->
        Logger.warning(
          "notification channels for #{inspect(subject)} could not be read: #{inspect(reason)}"
        )

        [{:email, nil}]
    end
  end

  defp route(:email, _available?, _user_id, _tenant_id, _addresses, _subject), do: {:email, nil}

  # A channel the organization cannot use goes by email, as an unlinked one
  # does (`accounts/FR-093`, `accounts/FR-043`).
  defp route(channel, available?, user_id, tenant_id, addresses, subject) do
    cond do
      not available? ->
        fallback(channel, subject, :unavailable)

      not Declaration.available_for?(channel, tenant_id) ->
        fallback(channel, subject, :unavailable)

      address = address(channel, user_id, addresses) ->
        {channel, address}

      true ->
        fallback(channel, subject, :unlinked)
    end
  end

  defp fallback(channel, subject, reason) do
    :telemetry.execute([:lagrange, :notification, :fallback], %{count: 1}, %{
      subject: subject,
      channel: channel,
      reason: reason
    })

    {:email, nil}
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
