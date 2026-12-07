defmodule Lagrange.Hosting.Mail.Relay do
  @moduledoc """
  Hands a message to the host relay with the gate's own login
  (`sandbox/FR-1565`), answering as `Lagrange.Mailer.Relay` does
  (`accounts/FR-085`): `{:ok, %{}}`, a refusal, or an unreachable relay.

  `config :lagrange_hosting, Lagrange.Hosting.Mail, relay: fun` replaces it
  with a function of the envelope sender, the recipients and the message.
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.Mail
  alias Lagrange.Mailer.Relay

  @doc "Sends `raw` from `from` to `recipients` through the relay."
  @spec deliver(String.t(), [String.t()], binary()) :: Relay.outcome()
  def deliver(from, recipients, raw) do
    case Mail.setting(:relay) do
      fun when is_function(fun, 3) -> fun.(from, recipients, raw)
      _relay -> through_relay(from, recipients, raw)
    end
  end

  defp through_relay(from, recipients, raw) do
    base = Lagrange.Config.get_env(:lagrange_kernel, Relay, [])
    settings = [password: Mail.setting(:relay_password)]

    if is_binary(settings[:password]) and settings[:password] != "" do
      {from, recipients, raw}
      |> :gen_smtp_client.send_blocking(
        relay: to_charlist(base[:host] || "127.0.0.1"),
        port: base[:port] || 587,
        username: to_charlist(Mail.setting(:relay_username) || ""),
        password: to_charlist(settings[:password]),
        auth: :always,
        tls: :never,
        ssl: false,
        no_mx_lookups: true,
        retries: 0
      )
      |> answer()
      |> Relay.verdict()
      |> Relay.redact(settings)
    else
      {:error,
       {:refused, :not_configured, "the gate has no relay login, so no message was sent."}}
    end
  end

  defp answer(receipt) when is_binary(receipt), do: {:ok, receipt}
  defp answer({:error, type, message}), do: {:error, {type, message}}
  defp answer({:error, reason}), do: {:error, reason}
end
