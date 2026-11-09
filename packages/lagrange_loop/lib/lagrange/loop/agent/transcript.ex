defmodule Lagrange.Loop.Agent.Transcript do
  @moduledoc """
  Reduces one agent CLI session transcript to the `stream-json` events a
  replayed coder turn reads (`coding-loop/FR-245`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Agent.Stream

  @leaks [
    ~r/sk-[A-Za-z0-9_-]{20,}/,
    ~r/[Bb]earer\s+[A-Za-z0-9._~+\/=-]{16,}/,
    ~r/\bgh[pousr]_[A-Za-z0-9]{30,}/,
    ~r/\bya29\.[A-Za-z0-9._-]{20,}/,
    ~r/\b(?:\d{1,3}\.){3}\d{1,3}\b/
  ]

  @doc """
  The fixture events of transcript `lines` with `home` written `~`, or
  `{:error, field}` naming the first field that holds a credential-shaped
  string or an IPv4 address.
  """
  @spec fixture([map()], String.t()) :: {:ok, [map()]} | {:error, String.t()}
  def fixture(lines, home) do
    session = Enum.find_value(lines, & &1["sessionId"])
    calls = Stream.calls(lines)

    assistants =
      for {call, i} <- Enum.with_index(calls) do
        %{
          "type" => "assistant",
          "session_id" => session,
          "message" => %{
            "id" => call.id,
            "usage" => usage(call),
            "content" =>
              call.tools
              |> Enum.with_index()
              |> Enum.map(fn {name, j} ->
                %{"type" => "tool_use", "id" => "t#{i}-#{j}", "name" => name}
              end)
          }
        }
      end

    total =
      Map.new([:input, :cache_creation, :cache_read, :output], fn key ->
        {key, calls |> Enum.map(&Map.fetch!(&1, key)) |> Enum.sum()}
      end)

    result = %{
      "type" => "result",
      "session_id" => session,
      "subtype" => "success",
      "is_error" => false,
      "result" => "recorded turn",
      "usage" => usage(total),
      "total_cost_usd" => cost(lines),
      "structured_output" => note(lines)
    }

    events = scrub(assistants ++ [result], home)

    case Enum.find_value(events, &leak(&1, [&1["type"]])) do
      nil -> {:ok, events}
      field -> {:error, field}
    end
  end

  defp usage(call),
    do: %{
      "input_tokens" => call.input,
      "cache_creation_input_tokens" => call.cache_creation,
      "cache_read_input_tokens" => call.cache_read,
      "output_tokens" => call.output
    }

  defp note(lines) do
    Enum.find_value(lines, fn
      %{"type" => "assistant", "message" => %{"content" => content}} when is_list(content) ->
        Enum.find_value(content, &(&1["name"] == "StructuredOutput" && &1["input"]))

      _line ->
        nil
    end)
  end

  defp cost(lines) do
    case Enum.find_value(lines, &(&1["type"] == "cost-state" && &1["totalCostUSD"])) do
      usd when is_float(usd) -> Float.round(usd, 6)
      usd -> usd
    end
  end

  defp scrub(text, home) when is_binary(text), do: String.replace(text, home, "~")
  defp scrub(list, home) when is_list(list), do: Enum.map(list, &scrub(&1, home))
  defp scrub(%{} = map, home), do: Map.new(map, fn {k, v} -> {k, scrub(v, home)} end)
  defp scrub(other, _home), do: other

  defp leak(text, path) when is_binary(text),
    do: if(Enum.any?(@leaks, &Regex.match?(&1, text)), do: Enum.join(path, "."))

  defp leak(list, path) when is_list(list),
    do: list |> Enum.with_index() |> Enum.find_value(fn {v, i} -> leak(v, path ++ [i]) end)

  defp leak(%{} = map, path),
    do: map |> Enum.sort() |> Enum.find_value(fn {k, v} -> leak(v, path ++ [k]) end)

  defp leak(_other, _path), do: nil
end
