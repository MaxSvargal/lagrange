defmodule Lagrange.Integrations.Directions.Sms do
  @moduledoc """
  The platform's `:sms` direction: a message is `%{to: phone, text: text}`,
  and `segments/1` counts the parts its text is billed as.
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

  @basic ~c"@£$¥èéùìòÇ\nØø\rÅåΔ_ΦΓΛΩΠΨΣΘΞÆæßÉ !\"#¤%&'()*+,-./0123456789:;<=>?¡ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÑÜ§¿abcdefghijklmnopqrstuvwxyzäöñüà"
         |> MapSet.new()
  @extension MapSet.new(~c"^{}\\[~]|€\f")

  @doc """
  The parts an SMS of `text` is billed as (`platform/FR-294`): in the GSM
  03.38 alphabet, its extension characters counting two, one part up to 160
  and 153 per part beyond; otherwise UCS-2, one part up to 70 UTF-16 code
  units and 67 per part beyond.
  """
  @spec segments(String.t()) :: pos_integer()
  def segments(text) when is_binary(text) do
    case gsm_units(text) do
      {:ok, units} ->
        parts(units, 160, 153)

      :ucs2 ->
        parts(div(byte_size(:unicode.characters_to_binary(text, :utf8, :utf16)), 2), 70, 67)
    end
  end

  defp gsm_units(text) do
    text
    |> String.to_charlist()
    |> Enum.reduce_while({:ok, 0}, fn char, {:ok, units} ->
      cond do
        MapSet.member?(@basic, char) -> {:cont, {:ok, units + 1}}
        MapSet.member?(@extension, char) -> {:cont, {:ok, units + 2}}
        true -> {:halt, :ucs2}
      end
    end)
  end

  defp parts(units, single, _each) when units <= single, do: 1
  defp parts(units, _single, each), do: div(units + each - 1, each)
end
