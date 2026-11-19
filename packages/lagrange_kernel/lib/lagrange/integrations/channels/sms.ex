defmodule Lagrange.Integrations.Channels.Sms do
  @moduledoc """
  The notification channel over the organization's own SMS connection
  (`accounts/FR-093`, `platform/FR-295`). A product declares
  `channel :sms, adapter: Lagrange.Integrations.Channels.Sms`; the person's
  phone is their enabled `:sms` messenger link.

  `available_for?/1` answers whether the organization has an active default
  SMS connection, so an organization without one, or with a paused one, gets
  the notification by email instead. `deliver/3` sends the sender's rendered
  title through `Lagrange.Integrations.deliver/4`, cut to
  `config :lagrange_kernel, Lagrange.Integrations, sms_parts:` parts
  (1 by default, `Lagrange.Integrations.Directions.Sms.segments/1`).
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Accounts.Notification.Channel

  require Logger

  alias Lagrange.Integrations
  alias Lagrange.Integrations.Directions
  alias Lagrange.Integrations.Failure

  @retry_after 60

  @impl true
  def available_for?(tenant_id), do: Integrations.deliverable?(tenant_id, :sms)

  @impl true
  def deliver(%{address: phone} = messenger, description, opts) do
    case Keyword.fetch(opts, :recipient) do
      {:ok, %{tenant_id: tenant_id}} ->
        text = cut(opts[:title] || messenger.text, parts())

        tenant_id
        |> Integrations.deliver(:sms, %{to: phone, text: text}, reference(opts))
        |> answer(description)

      :error ->
        Logger.warning("#{description}: an SMS names no organization, not sent")
        :ok
    end
  end

  defp reference(opts) do
    case opts[:case] do
      nil -> []
      case_key -> [reference: "notification:#{case_key}"]
    end
  end

  # A failure is counted on the connection and kept in its exchange log; only
  # one that may pass later is held and tried again.
  defp answer({:ok, _receipt}, _description), do: :ok

  defp answer(
         {:error, %Failure{permanent?: false, needs_person?: false} = failure},
         _description
       ),
       do: {:retry_after, failure.retry_after || @retry_after}

  defp answer({:error, reason}, description) do
    Logger.warning("#{description}: the SMS was not sent: #{inspect(reason)}")
    :ok
  end

  defp parts,
    do: Lagrange.Config.get_env(:lagrange_kernel, Integrations, [])[:sms_parts] || 1

  @doc false
  @spec cut(String.t(), pos_integer()) :: String.t()
  def cut(text, parts) do
    if Directions.Sms.segments(text) <= parts do
      text
    else
      text
      |> String.graphemes()
      |> Enum.reduce_while("", fn grapheme, kept ->
        longer = kept <> grapheme
        if Directions.Sms.segments(longer) <= parts, do: {:cont, longer}, else: {:halt, kept}
      end)
    end
  end
end
