defmodule Lagrange.ModelAccess.Cli.UsageLimit do
  @moduledoc """
  The Claude CLI's own limit line, read as a provider refusal
  (`model-access/FR-066`). The CLI hands a spent subscription back as the
  answer of a `success` result, so only a text that opens with the CLI's
  line is one: an answer that discusses a limit stays an answer.
  """
  @moduledoc tier: :internal

  alias Lagrange.ModelAccess.Backend

  @usage ~r/\A\s*(?:You['’]ve hit (?:your|the Claude) [^.\n]{0,30}?limit\b|(?:Claude AI usage|5-hour|weekly|usage) limit reached\s*(?:\||\z))/iu
  @rate ~r/\A\s*(?:API Error:\s*)?(?:You['’]ve hit your rate limit\b|rate limit reached\s*(?:\||\z))/iu
  @epoch ~r/\|(\d{10})\b/
  @clock ~r/resets\s+(?:at\s+)?(?:([a-z]{3})\s+(\d{1,2}),?\s+(?:at\s+)?)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)(?:\s*\(([^)]+)\))?/i
  @months ~w(jan feb mar apr may jun jul aug sep oct nov dec)

  @doc """
  The refusal `text` opens with: `:quota` for a usage limit, `:rate_limit`
  for a rate limit, with `retry_after_ms` up to the reset the line names.
  """
  @spec refusal(String.t()) :: {:refused, Backend.Refusal.t()} | :not_a_refusal
  def refusal(text) when is_binary(text) do
    cond do
      text =~ @rate -> refused(:rate_limit, text)
      text =~ @usage -> refused(:quota, text)
      true -> :not_a_refusal
    end
  end

  defp refused(reason, text) do
    {:refused,
     Backend.refusal(reason, "the provider refused: #{String.slice(text, 0, 300)}",
       retry_after_ms: reset_ms(text)
     )}
  end

  defp reset_ms(text) do
    case {Regex.run(@epoch, text), Regex.run(@clock, text)} do
      {[_, epoch], _} -> max(String.to_integer(epoch) * 1000 - System.os_time(:millisecond), 0)
      {nil, [_ | parts]} -> clock_ms(parts ++ List.duplicate("", 6 - length(parts)))
      {nil, nil} -> nil
    end
  end

  # The CLI writes the reset as a clock time, with a date when it is days away.
  defp clock_ms([month, day, hour, minute, half, zone]) do
    now = local_now(zone)
    hour = rem(String.to_integer(hour), 12) + if(String.downcase(half) == "pm", do: 12, else: 0)

    with {:ok, time} <- Time.new(hour, String.to_integer("0" <> minute), 0),
         {:ok, date} <- date(NaiveDateTime.to_date(now), String.downcase(month), day) do
      at = NaiveDateTime.new!(date, time)

      at =
        if month == "" and NaiveDateTime.before?(at, now),
          do: NaiveDateTime.add(at, 1, :day),
          else: at

      max(NaiveDateTime.diff(at, now, :millisecond), 0)
    else
      _not_a_time -> nil
    end
  end

  defp date(today, "", _day), do: {:ok, today}

  defp date(today, month, day) do
    number = (Enum.find_index(@months, &(&1 == month)) || 12) + 1
    # A limit resets within days: a month behind today is next year's.
    year = if number < today.month, do: today.year + 1, else: today.year
    Date.new(year, number, String.to_integer(day))
  end

  # The platform carries no zone database: the system's `date` reads the zone.
  defp local_now(zone) do
    env = if zone == "", do: [], else: [{"TZ", zone}]
    {out, 0} = System.cmd("date", ["+%Y-%m-%dT%H:%M:%S"], env: env)
    out |> String.trim() |> NaiveDateTime.from_iso8601!()
  end
end
