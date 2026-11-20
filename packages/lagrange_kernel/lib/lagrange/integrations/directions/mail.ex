defmodule Lagrange.Integrations.Directions.Mail do
  @moduledoc """
  The platform's `:mail` direction: a message is `%{to: address, subject:
  subject, text: text}`, with an optional `html:`.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Integrations.Direction

  @impl true
  def validate(%{to: to, subject: subject, text: text})
      when is_binary(to) and is_binary(subject) and is_binary(text) do
    if String.contains?(to, "@"), do: :ok, else: {:error, "a mail names no address"}
  end

  def validate(_message), do: {:error, "a mail is %{to: address, subject: subject, text: text}"}
end
