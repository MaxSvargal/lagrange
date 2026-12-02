defmodule Lagrange.Integrations.Directions.Mail do
  @moduledoc """
  The platform's `:mail` direction: a message is `%{to: address, subject:
  subject, text: text}`, `to` one address or a list of them, with optional
  `html:`, `cc:` and `attachments:`.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Integrations.Direction

  @impl true
  def validate(%{to: to, subject: subject, text: text})
      when is_binary(subject) and is_binary(text) do
    addresses = List.wrap(to)

    if addresses != [] and Enum.all?(addresses, &address?/1),
      do: :ok,
      else: {:error, "a mail names no address"}
  end

  def validate(_message), do: {:error, "a mail is %{to: address, subject: subject, text: text}"}

  defp address?(address) when is_binary(address), do: String.contains?(address, "@")
  defp address?({_name, address}) when is_binary(address), do: String.contains?(address, "@")
  defp address?(_other), do: false
end
