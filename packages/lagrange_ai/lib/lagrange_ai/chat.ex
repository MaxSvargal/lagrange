defmodule LagrangeAi.Chat do
  @moduledoc """
  One turn of a conversation (`design/FR-342`, `design/FR-343`): the model
  is asked, a tool it calls is run and its result handed back, until it
  answers in words. A tool that would change data answers with a proposal
  the person confirms later, never with the change.
  """

  alias LagrangeAi.Gateway

  @rounds 4
  @proposed "Proposed. Nothing has changed: the person confirms it in the chat."

  @type tool_answer :: {:result, term()} | {:proposal, map()} | {:error, String.t()}

  @doc """
  Answers `messages` (Anthropic message maps, oldest first). Options:
  `:system`, `:model`, `:tools` (Anthropic tool definitions), `:run_tool`
  (`fn name, input -> tool_answer() end`) and `:on_text`.
  """
  @spec turn([map()], keyword()) ::
          {:ok, %{text: String.t(), proposals: [map()]}} | {:error, Gateway.failure()}
  def turn(messages, opts) do
    round(messages, [], 0, opts)
  end

  defp round(messages, proposals, round, opts) do
    case Gateway.chat(request(messages, opts), Keyword.get(opts, :on_text, fn _text -> :ok end)) do
      {:ok, %{tool_calls: []} = reply} ->
        {:ok, %{text: reply.text, proposals: proposals}}

      {:ok, reply} when round + 1 >= @rounds ->
        {:ok, %{text: reply.text, proposals: proposals}}

      {:ok, reply} ->
        answers = Enum.map(reply.tool_calls, &{&1, run(&1, opts)})
        proposed = for {_call, {:proposal, proposal}} <- answers, do: proposal

        asked =
          if(reply.text == "", do: [], else: [%{"type" => "text", "text" => reply.text}]) ++
            Enum.map(reply.tool_calls, fn call ->
              %{"type" => "tool_use", "id" => call.id, "name" => call.name, "input" => call.input}
            end)

        results =
          Enum.map(answers, fn {call, answer} ->
            %{"type" => "tool_result", "tool_use_id" => call.id, "content" => content(answer)}
            |> Map.merge(if match?({:error, _}, answer), do: %{"is_error" => true}, else: %{})
          end)

        round(
          messages ++
            [
              %{"role" => "assistant", "content" => asked},
              %{"role" => "user", "content" => results}
            ],
          proposals ++ proposed,
          round + 1,
          opts
        )

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp request(messages, opts) do
    tools = Keyword.get(opts, :tools, [])

    %{"messages" => messages}
    |> put("system", Keyword.get(opts, :system))
    |> put("model", Keyword.get(opts, :model))
    |> put("tools", if(tools == [], do: nil, else: tools))
  end

  defp put(map, _key, value) when value in [nil, ""], do: map
  defp put(map, key, value), do: Map.put(map, key, value)

  defp run(call, opts) do
    case Keyword.get(opts, :run_tool) do
      nil -> {:error, "There is no tool named #{call.name}."}
      run -> run.(call.name, call.input)
    end
  rescue
    error -> {:error, "The tool failed: " <> Exception.message(error)}
  end

  defp content({:result, result}) when is_binary(result), do: result
  defp content({:result, result}), do: Jason.encode!(result)
  defp content({:proposal, _proposal}), do: @proposed
  defp content({:error, message}), do: message
end
