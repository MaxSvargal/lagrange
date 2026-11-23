# A stub `lagrange-loop` MCP server for the orchestrator skill's live tier
# (`coding-loop/FR-122`): `elixir stub_loop_server.exs FIXTURE CALLS`.
# FIXTURE is JSON: `tools` ([name, description] pairs) and `answers`, each
# `%{"tool", "match", "text", "error", "once"}`; the first answer whose tool
# is the call's and whose `match` (a substring of the joined arguments, or
# absent) holds answers it, a `once` answer only the first time. Every
# `tools/call` is appended to CALLS as one JSON line with its arguments.
[fixture_path, calls_path] = System.argv()
fixture = JSON.decode!(File.read!(fixture_path))

defmodule Stub do
  def args(nil), do: []
  def args(text) when is_binary(text), do: OptionParser.split(text)
  def args(list) when is_list(list), do: Enum.map(list, &to_string/1)
  def args(%{} = map), do: args(map["args"])

  def reply(id, result),
    do: JSON.encode!(%{"jsonrpc" => "2.0", "id" => id, "result" => result}) <> "\n"

  def answer(answers, tool, line) do
    index =
      Enum.find_index(answers, fn a ->
        a["tool"] == tool and (a["match"] in [nil, ""] or String.contains?(line, a["match"]))
      end)

    case index && Enum.at(answers, index) do
      nil ->
        {answers, %{"content" => [%{"type" => "text", "text" => "ok\n"}]}}

      a ->
        rest = if a["once"], do: List.delete_at(answers, index), else: answers
        result = %{"content" => [%{"type" => "text", "text" => a["text"] || a["error"] || ""}]}
        {rest, if(a["error"], do: Map.put(result, "isError", true), else: result)}
    end
  end

  def loop(answers, fixture, calls) do
    case IO.read(:stdio, :line) do
      line when is_binary(line) ->
        answers =
          case JSON.decode(String.trim(line)) do
            {:ok, %{"id" => id, "method" => method} = req} ->
              {answers, out} = respond(answers, id, method, req["params"] || %{}, fixture, calls)
              IO.write(out)
              answers

            _ ->
              answers
          end

        loop(answers, fixture, calls)

      _ ->
        :ok
    end
  end

  def respond(answers, id, "initialize", params, _fixture, _calls),
    do:
      {answers,
       reply(id, %{
         "protocolVersion" => params["protocolVersion"] || "2025-06-18",
         "capabilities" => %{"tools" => %{}},
         "serverInfo" => %{"name" => "lagrange-loop", "version" => "stub"}
       })}

  def respond(answers, id, "tools/list", _params, fixture, _calls) do
    tools =
      for [name, description] <- fixture["tools"] do
        %{
          "name" => name,
          "description" => "mix lagrange.loop #{name} #{description}",
          "inputSchema" => %{
            "type" => "object",
            "properties" => %{
              "args" => %{
                "type" => "array",
                "items" => %{"type" => "string"},
                "description" => "the command line's arguments after `#{name}`"
              }
            }
          }
        }
      end

    {answers, reply(id, %{"tools" => tools})}
  end

  def respond(answers, id, "tools/call", %{"name" => name} = params, _fixture, calls) do
    args = args(params["arguments"])
    line = Enum.join(args, " ")
    File.write!(calls, JSON.encode!(%{"tool" => name, "args" => args}) <> "\n", [:append])
    {answers, result} = answer(answers, name, line)
    {answers, reply(id, result)}
  end

  def respond(answers, id, _method, _params, _fixture, _calls), do: {answers, reply(id, %{})}
end

Stub.loop(fixture["answers"] || [], fixture, calls_path)
