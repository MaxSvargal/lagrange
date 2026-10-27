defmodule Lagrange.Accounts.Workers.DeliverMessengerWorker do
  @moduledoc """
  A messenger message held for the time the messenger asked
  (`accounts/FR-043`, as `accounts/FR-036` holds mail). It is sent through
  `Lagrange.Accounts.Notification.Channel`, so a blocked chat still falls back
  to the mail, carried in the args.
  """
  @moduledoc tier: :internal
  use Oban.Worker, queue: :notifications, max_attempts: 20

  import Swoosh.Email

  alias Lagrange.Accounts.Notification.Channel

  @doc false
  @spec hold(
          atom(),
          Channel.messenger_message(),
          Swoosh.Email.t(),
          String.t(),
          keyword(),
          pos_integer()
        ) ::
          :ok
  def hold(channel, messenger, %Swoosh.Email{} = mail, description, opts, seconds) do
    %{
      "channel" => Atom.to_string(channel),
      "address" => messenger.address,
      "text" => messenger.text,
      "action" =>
        opts[:action] && Map.new(opts[:action], fn {k, v} -> {Atom.to_string(k), v} end),
      "description" => description,
      "mailed" => opts[:mailed?] == true,
      "mail" => %{
        "from" => address(mail.from),
        "to" => Enum.map(mail.to, &address/1),
        "subject" => mail.subject,
        "html_body" => mail.html_body,
        "language" => mail.provider_options[:global_language]
      }
    }
    |> new(schedule_in: seconds)
    |> Oban.insert()

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    channel = String.to_existing_atom(args["channel"])
    messenger = %{address: args["address"], text: args["text"]}
    action = if a = args["action"], do: [action: %{label: a["label"], path: a["path"]}], else: []
    opts = [mailed?: args["mailed"] == true] ++ action

    case Channel.messenger(channel, messenger, mail(args["mail"]), args["description"], opts) do
      {:retry_after, seconds} -> {:snooze, seconds}
      :ok -> :ok
    end
  end

  defp mail(m) do
    new()
    |> from(List.to_tuple(m["from"]))
    |> to(Enum.map(m["to"], &List.to_tuple/1))
    |> subject(m["subject"])
    |> html_body(m["html_body"])
    |> language(m["language"])
  end

  defp language(email, nil), do: email
  defp language(email, language), do: put_provider_option(email, :global_language, language)

  defp address({name, address}), do: [name, address]
  defp address(address) when is_binary(address), do: ["", address]
end
