defmodule Lagrange.Integrations.Directions.Sms do
  @moduledoc """
  The platform's `:sms` direction: a message is `%{to: phone, text: text}`.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Integrations.Direction

  @impl true
  def validate(%{to: to, text: text}) when is_binary(to) and is_binary(text) do
    cond do
      String.trim(to) == "" -> {:error, "an SMS names no phone"}
      text == "" -> {:error, "an SMS has no text"}
      true -> :ok
    end
  end

  def validate(_message), do: {:error, "an SMS is %{to: phone, text: text}"}
end
