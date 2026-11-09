defmodule Gatehouse.OpenSpec.Sessions.Transcript do
  @moduledoc """
  Reads one agent from the harness's transcript: per message id its last
  usage, model, effort, times, tool uses and whether it held text or ended
  in a question; the brief's never-ask marker as a boolean; stalls; the
  answer time of each `AskUserQuestion`; and a timeline of line times. No
  text leaves this module.
  """
  @moduledoc tier: :internal

  @start %{
    order: [],
    messages: %{},
    session: nil,
    branch: nil,
    never_ask: nil,
    asks: %{},
    waits: [],
    waiting_since: nil,
    stalls: 0,
    timeline: []
  }

  @doc "The session and subagent transcripts under `dir`, sessions first."
  @spec list(Path.t()) :: [{Path.t(), :session | :subagent}]
  def list(dir) do
    sessions = for file <- Path.wildcard(Path.join([dir, "*", "*.jsonl"])), do: {file, :session}

    subagents =
      for file <- Path.wildcard(Path.join([dir, "*", "*", "subagents", "agent-*.jsonl"])),
          do: {file, :subagent}

    Enum.sort(sessions) ++ Enum.sort(subagents)
  end

  @doc "The first `cwd` a transcript names, or nil."
  @spec first_cwd(Path.t()) :: String.t() | nil
  def first_cwd(file) do
    file
    |> File.stream!()
    |> Enum.find_value(fn line ->
      case JSON.decode(line) do
        {:ok, %{"cwd" => cwd}} when is_binary(cwd) -> cwd
        _ -> nil
      end
    end)
  end

  @doc """
  The agent in `file`; `settings` holds the lower-case never-ask
  `markers` and `stall_ms`.
  """
  @spec read(Path.t(), :session | :subagent, String.t(), map()) :: map()
  def read(file, kind, cwd, settings) do
    acc =
      file
      |> File.stream!()
      |> Enum.reduce(Map.put(@start, :settings, settings), fn line, acc ->
        case JSON.decode(line) do
          {:ok, %{} = entry} -> take(acc, entry)
          _ -> acc
        end
      end)

    meta = meta(file, kind)

    %{
      id: agent_id(file, kind),
      kind: kind,
      file: file,
      cwd: cwd,
      branch: acc.branch,
      parent: if(kind == :subagent, do: meta["parentAgentId"] || acc.session),
      finished: meta["finished"],
      order: Enum.reverse(acc.order),
      messages: acc.messages,
      never_ask: acc.never_ask == true,
      asks: map_size(acc.asks),
      waits: Enum.reverse(acc.waits),
      stalls: acc.stalls,
      timeline: Enum.reverse(acc.timeline)
    }
  end

  defp take(acc, entry) do
    acc = %{
      acc
      | session: acc.session || entry["sessionId"],
        branch: acc.branch || entry["gitBranch"]
    }

    at = ms(entry["timestamp"])

    case entry do
      %{"type" => "assistant", "message" => %{"id" => _, "usage" => %{}} = message} ->
        assistant(acc, entry, message, at)

      %{"type" => "user", "message" => %{} = message} ->
        %{acc | waiting_since: at, timeline: [{at, false} | acc.timeline]}
        |> brief(message["content"])
        |> answered(message["content"], entry["timestamp"], at)

      _ ->
        acc
    end
  end

  # The harness writes one line per content block and repeats the usage on
  # each; a message is its id, and its record the union of its lines.
  defp assistant(acc, entry, %{"id" => id} = message, at) do
    blocks = List.wrap(message["content"])
    acc = acc |> stall(at) |> asked(blocks, at)
    previous = Map.get(acc.messages, id)
    tools = for %{"type" => "tool_use", "id" => tool} <- blocks, do: tool
    texts = for %{"type" => "text", "text" => text} <- blocks, String.trim(text) != "", do: text

    %{
      acc
      | order: if(previous, do: acc.order, else: [id | acc.order]),
        messages: Map.put(acc.messages, id, record(previous, entry, message, tools, texts)),
        timeline: [{at, texts != [] and tools == []} | acc.timeline]
    }
  end

  defp record(nil, entry, message, tools, texts),
    do:
      record(
        %{
          effort: nil,
          first: nil,
          last: nil,
          tools: MapSet.new(),
          text?: false,
          question?: false
        },
        entry,
        message,
        tools,
        texts
      )

  defp record(previous, entry, message, tools, texts) do
    %{
      usage: message["usage"],
      model: message["model"],
      effort: entry["effort"] || previous.effort,
      first: previous.first || entry["timestamp"],
      last: entry["timestamp"] || previous.last,
      tools: MapSet.union(previous.tools, MapSet.new(tools)),
      text?: texts != [] or previous.text?,
      question?:
        case List.last(texts) do
          nil -> previous.question?
          text -> text |> String.trim() |> String.ends_with?("?")
        end
    }
  end

  # A gap from a user line or tool result to the next assistant line; the
  # time a tool runs, from its use to its result, is not one.
  defp stall(%{waiting_since: since} = acc, at) when is_integer(since) and is_integer(at) do
    stalls = if at - since >= acc.settings.stall_ms, do: acc.stalls + 1, else: acc.stalls
    %{acc | stalls: stalls, waiting_since: nil}
  end

  defp stall(acc, _at), do: %{acc | waiting_since: nil}

  defp asked(acc, blocks, at) do
    asks =
      for %{"type" => "tool_use", "name" => "AskUserQuestion", "id" => tool} <- blocks,
          into: acc.asks,
          do: {tool, at}

    %{acc | asks: asks}
  end

  # The brief is the first user line with text; only whether it holds a
  # never-ask marker is kept.
  defp brief(%{never_ask: nil} = acc, content) do
    case text_of(content) do
      "" ->
        acc

      text ->
        text = String.downcase(text)
        %{acc | never_ask: Enum.any?(acc.settings.markers, &String.contains?(text, &1))}
    end
  end

  defp brief(acc, _content), do: acc

  defp text_of(content) when is_binary(content), do: content

  defp text_of(content) when is_list(content),
    do: Enum.map_join(for(%{"type" => "text", "text" => text} <- content, do: text), "\n", & &1)

  defp text_of(_content), do: ""

  defp answered(acc, content, timestamp, at) do
    waits =
      for %{"type" => "tool_result", "tool_use_id" => tool} <- List.wrap(content),
          asked_at = acc.asks[tool],
          is_integer(asked_at) and is_integer(at),
          reduce: acc.waits do
        waits -> [{tool, at - asked_at, timestamp} | waits]
      end

    %{acc | waits: waits}
  end

  defp ms(timestamp) when is_binary(timestamp) do
    case DateTime.from_iso8601(timestamp) do
      {:ok, at, _} -> DateTime.to_unix(at, :millisecond)
      _ -> nil
    end
  end

  defp ms(_timestamp), do: nil

  @doc """
  The times of the `SendMessage` uses naming each subagent of `agents`,
  read from the transcripts of the sessions they belong to, whatever
  their `cwd`.
  """
  @spec sends([map()]) :: %{String.t() => [integer()]}
  def sends(agents) do
    agents
    |> Enum.filter(&(&1.kind == :subagent))
    |> Enum.map(&session_files/1)
    |> Enum.uniq()
    |> Enum.flat_map(& &1)
    |> Enum.flat_map(&sends_in/1)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  defp session_files(%{file: file}) do
    session = file |> Path.dirname() |> Path.dirname()

    [session <> ".jsonl" | Path.wildcard(Path.join([session, "subagents", "agent-*.jsonl"]))]
    |> Enum.filter(&File.regular?/1)
  end

  defp sends_in(file) do
    file
    |> File.stream!()
    |> Stream.filter(&String.contains?(&1, "SendMessage"))
    |> Enum.flat_map(fn line ->
      with {:ok, %{"type" => "assistant", "message" => %{"content" => [_ | _] = blocks}} = entry} <-
             JSON.decode(line),
           at when is_integer(at) <- ms(entry["timestamp"]) do
        for %{"type" => "tool_use", "name" => "SendMessage", "input" => %{} = input} <- blocks,
            to = input["to"] || input["recipient"],
            is_binary(to),
            do: {to, at}
      else
        _ -> []
      end
    end)
  end

  defp agent_id(file, :session), do: Path.basename(file, ".jsonl")

  defp agent_id(file, :subagent),
    do: file |> Path.basename(".jsonl") |> String.replace_prefix("agent-", "")

  defp meta(file, :subagent) do
    with {:ok, text} <- File.read(String.replace_suffix(file, ".jsonl", ".meta.json")),
         {:ok, %{} = meta} <- JSON.decode(text) do
      meta
    else
      _ -> %{}
    end
  end

  defp meta(_file, :session), do: %{}
end
