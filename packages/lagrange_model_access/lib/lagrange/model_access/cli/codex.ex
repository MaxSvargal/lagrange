defmodule Lagrange.ModelAccess.Cli.Codex do
  @moduledoc """
  The `codex_cli` harness kind (`model-access/FR-078`): the `codex exec --json`
  arguments, the generated `CODEX_HOME/config.toml`, and the reader that turns
  Codex's lines into the event shapes `Lagrange.Engine.Roles.Model.Harness.Wire`
  reads for a Claude turn.

  | Codex line | Harness event |
  |---|---|
  | `thread.started` | `system`/`init`: session id, the launch's model, `apiKeySource: "CODEX_AUTH_FILE"` |
  | `item.completed` `agent_message` | `assistant` text block |
  | `item.completed` `reasoning` | `assistant` thinking block |
  | `item.started` of a tool item | `assistant` `tool_use` |
  | `item.completed` of a tool item | `user` `tool_result` (and its `tool_use` when no start was read) |
  | `item.completed` `error` | nothing: a warning, the turn goes on |
  | `turn.completed` | `result` with the final message and, when reported, `usage` |
  | `turn.failed` | `result` with `is_error` and the failure's message |

  Tool items: `command_execution` is `Bash`; `file_change` is one `Write`
  (`add`) or `Edit` per path; `mcp_tool_call` is `mcp__<server>__<tool>`.
  """
  @moduledoc tier: :internal

  alias Lagrange.ModelAccess.Backend.Refusal
  alias Lagrange.ModelAccess.Pins

  @kind "codex_cli"
  @default_command "codex"

  @typedoc "What the reader carries from one line to the next."
  @type reader :: %{
          model: String.t() | nil,
          session_id: String.t() | nil,
          text: String.t() | nil,
          error: String.t() | nil,
          started: MapSet.t()
        }

  @doc "The harness kind a launch on `provider` runs."
  @spec kind(atom() | nil) :: :claude_cli | :codex_cli
  def kind(:openai), do: :codex_cli
  def kind(_provider), do: :claude_cli

  @doc "The Codex executable, `config :lagrange_model_access, #{inspect(__MODULE__)}, command:`."
  @spec command() :: String.t()
  def command do
    __MODULE__ |> Lagrange.ModelAccess.Config.of() |> Keyword.get(:command, @default_command)
  end

  @spec default_command() :: String.t()
  def default_command, do: @default_command

  @doc """
  The argv of one `codex exec` launch; the prompt goes on stdin (`-`).
  `cd` is the child's working directory.
  """
  @spec args(keyword(), String.t()) :: [String.t()]
  def args(opts, cd) when is_binary(cd) do
    selection = Pins.selection(opts)

    ["exec", "--json", "--skip-git-repo-check"] ++
      flag("-m", selection.model) ++
      flag("-c", selection.effort && "model_reasoning_effort=#{selection.effort}") ++
      ["--dangerously-bypass-approvals-and-sandbox", "-C", cd, "-"]
  end

  defp flag(_flag, nil), do: []
  defp flag(flag, value), do: [flag, to_string(value)]

  # `model-access/FR-081`: no API key and no credential of the other harness.
  @dropped_env [
    "OPENAI_API_KEY",
    "ANTHROPIC_API_KEY" | Lagrange.ModelAccess.Cli.Env.credential_env_names()
  ]

  @doc """
  The caller's `env` for a Codex child: without `OPENAI_API_KEY`,
  `ANTHROPIC_API_KEY` or a Claude credential, and with `CODEX_HOME` inside
  `agent_home`, so the host user's `~/.codex` is never read.
  """
  @spec env([{String.t(), String.t()}], String.t()) :: [{String.t(), String.t()}]
  def env(env, agent_home) do
    kept = Enum.reject(env, fn {name, _value} -> to_string(name) in @dropped_env end)
    kept ++ [{"CODEX_HOME", home(agent_home)}]
  end

  @doc """
  Whether a stage's built-in tool set can run on Codex: its shell cannot be
  removed, so a set without `Bash` is `{:error, {:unsupported_tools, tools}}`.
  """
  @spec supported_tools(String.t() | [String.t()]) ::
          :ok | {:error, {:unsupported_tools, [String.t()]}}
  def supported_tools(tools) when is_list(tools) do
    if "Bash" in tools, do: :ok, else: {:error, {:unsupported_tools, tools}}
  end

  def supported_tools(_default), do: :ok

  @doc "Where `CODEX_HOME` sits inside the agent home."
  @spec home(String.t()) :: String.t()
  def home(agent_home), do: Path.join(agent_home, ".codex")

  @doc """
  The files a launch writes into the agent home: `.codex/config.toml`, and
  `.codex/auth.json` from `opts[:codex_sign_in]`.
  """
  @spec home_files(keyword()) :: [{String.t(), String.t()}]
  def home_files(opts) do
    sign_in =
      case Keyword.get(opts, :codex_sign_in) do
        content when is_binary(content) -> [{".codex/auth.json", content}]
        _none -> []
      end

    [{".codex/config.toml", config_toml(opts)} | sign_in]
  end

  @doc """
  The `config.toml` a launch's `CODEX_HOME` holds: the MCP servers of
  `opts[:mcp_config]` and nothing else.
  """
  @spec config_toml(keyword()) :: String.t()
  def config_toml(opts) do
    case Keyword.get(opts, :mcp_config) do
      %{"mcpServers" => servers} when is_map(servers) ->
        servers |> Enum.sort() |> Enum.map_join("\n", &server_table/1)

      _none ->
        ""
    end
  end

  defp server_table({name, %{"url" => url} = server}) do
    timeout =
      case Map.get(server, "timeout") do
        ms when is_integer(ms) -> "tool_timeout_sec = #{div(ms, 1000)}\n"
        _none -> ""
      end

    "[mcp_servers.#{toml_string(name)}]\nurl = #{toml_string(url)}\n" <> timeout
  end

  defp server_table(_stdio_or_unknown), do: ""

  defp toml_string(value), do: Jason.encode!(to_string(value))

  @doc """
  The text a launch writes to the child's stdin: `opts[:system]`'s layers,
  then the prompt.
  """
  @spec prompt(String.t(), keyword()) :: String.t()
  def prompt(prompt, opts) do
    case Enum.reject(List.wrap(Keyword.get(opts, :system)), &(&1 in [nil, ""])) do
      [] -> prompt
      layers -> Enum.join(layers ++ [prompt], "\n\n")
    end
  end

  @doc "A reader for one launch, carrying the model the launch named."
  @spec reader(keyword()) :: reader()
  def reader(opts \\ []) do
    %{
      model: Pins.selection(opts).model,
      session_id: nil,
      text: nil,
      error: nil,
      started: MapSet.new()
    }
  end

  @doc "Reads one decoded Codex line into harness events."
  @spec read(map(), reader()) :: {[map()], reader()}
  def read(%{"type" => "thread.started", "thread_id" => id}, reader) do
    init = %{
      "type" => "system",
      "subtype" => "init",
      "session_id" => id,
      "model" => reader.model,
      "apiKeySource" => "CODEX_AUTH_FILE",
      "harness_kind" => @kind
    }

    {[init], %{reader | session_id: id}}
  end

  def read(%{"type" => "item.started", "item" => %{"id" => id} = item}, reader) do
    case tool_uses(item) do
      [] -> {[], reader}
      uses -> {[assistant(reader, uses)], %{reader | started: MapSet.put(reader.started, id)}}
    end
  end

  def read(%{"type" => "item.completed", "item" => item}, reader), do: completed(item, reader)

  def read(%{"type" => "error", "message" => message}, reader) when is_binary(message),
    do: {[], %{reader | error: message}}

  def read(%{"type" => "turn.completed"} = line, reader) do
    result =
      reader
      |> result("success", false, reader.text || "")
      |> put_usage(Map.get(line, "usage"))

    {[result], reader}
  end

  def read(%{"type" => "turn.failed"} = line, reader) do
    message = get_in(line, ["error", "message"]) || reader.error || "the Codex turn failed"
    {[result(reader, "error_during_execution", true, message)], reader}
  end

  def read(_line, reader), do: {[], reader}

  defp completed(%{"type" => "agent_message", "text" => text}, reader) when is_binary(text),
    do: {[assistant(reader, [%{"type" => "text", "text" => text}])], %{reader | text: text}}

  defp completed(%{"type" => "reasoning", "text" => text}, reader) when is_binary(text),
    do: {[assistant(reader, [%{"type" => "thinking", "thinking" => text}])], reader}

  defp completed(%{"id" => id} = item, reader) do
    case tool_uses(item) do
      [] ->
        {[], reader}

      uses ->
        announced = if MapSet.member?(reader.started, id), do: [], else: [assistant(reader, uses)]
        results = Enum.map(uses, &tool_result(&1, item))

        {announced ++ [user(reader, results)],
         %{reader | started: MapSet.delete(reader.started, id)}}
    end
  end

  defp completed(_item, reader), do: {[], reader}

  defp tool_uses(%{"type" => "command_execution", "id" => id} = item),
    do: [tool_use(id, "Bash", %{"command" => Map.get(item, "command")})]

  defp tool_uses(%{"type" => "file_change", "id" => id, "changes" => changes})
       when is_list(changes) do
    changes
    |> Enum.with_index()
    |> Enum.map(fn {change, index} ->
      tool_use("#{id}:#{index}", file_tool(change), %{"file_path" => Map.get(change, "path")})
    end)
  end

  defp tool_uses(%{"type" => "mcp_tool_call", "id" => id} = item) do
    name = "mcp__#{Map.get(item, "server")}__#{Map.get(item, "tool")}"
    [tool_use(id, name, Map.get(item, "arguments") || %{})]
  end

  defp tool_uses(_item), do: []

  defp file_tool(%{"kind" => "add"}), do: "Write"
  defp file_tool(_change), do: "Edit"

  defp tool_use(id, name, input),
    do: %{"type" => "tool_use", "id" => id, "name" => name, "input" => input}

  defp tool_result(%{"id" => id}, item) do
    %{
      "type" => "tool_result",
      "tool_use_id" => id,
      "content" => tool_output(item),
      "is_error" => tool_error?(item)
    }
  end

  defp tool_output(%{"type" => "command_execution"} = item),
    do: Map.get(item, "aggregated_output") || ""

  defp tool_output(%{"type" => "mcp_tool_call", "error" => %{"message" => message}}),
    do: message

  defp tool_output(%{"type" => "mcp_tool_call", "result" => %{"content" => content}})
       when is_list(content),
       do: content

  defp tool_output(%{"status" => status}), do: to_string(status)
  defp tool_output(_item), do: ""

  defp tool_error?(%{"status" => "failed"}), do: true

  defp tool_error?(%{"type" => "mcp_tool_call", "error" => error}) when not is_nil(error),
    do: true

  defp tool_error?(%{"type" => "command_execution", "exit_code" => code})
       when is_integer(code) and code != 0,
       do: true

  defp tool_error?(_item), do: false

  defp assistant(reader, content) do
    %{
      "type" => "assistant",
      "session_id" => reader.session_id,
      "message" => %{"role" => "assistant", "model" => reader.model, "content" => content}
    }
  end

  defp user(reader, content) do
    %{
      "type" => "user",
      "session_id" => reader.session_id,
      "message" => %{"role" => "user", "content" => content}
    }
  end

  defp result(reader, subtype, error?, text) do
    %{
      "type" => "result",
      "subtype" => subtype,
      "is_error" => error?,
      "result" => text,
      "session_id" => reader.session_id,
      "uuid" => reader.session_id,
      "harness_kind" => @kind
    }
  end

  @usage_fields [
    {"input_tokens", "input_tokens"},
    {"cached_input_tokens", "cache_read_input_tokens"},
    {"cache_write_input_tokens", "cache_creation_input_tokens"},
    {"output_tokens", "output_tokens"}
  ]

  # ⚠️ `reasoning_output_tokens` is part of `output_tokens`, so it is not added.
  defp put_usage(result, %{} = usage) do
    counts =
      for {codex, harness} <- @usage_fields, is_integer(usage[codex]), into: %{} do
        {harness, usage[codex]}
      end

    Map.put(result, "usage", counts)
  end

  defp put_usage(result, _absent), do: result

  @doc """
  What a failed Codex turn's message says about the provider: a spent plan
  is `:quota` with the reset it names, a rate limit `:rate_limit`, a model
  the ChatGPT plan does not serve `:authentication`.
  """
  @spec refusal(String.t()) :: {:refused, Refusal.t()} | :not_a_refusal
  def refusal(message) when is_binary(message) do
    detail = "the provider refused: #{String.slice(message, 0, 300)}"

    cond do
      message =~ ~r/usage limit|quota exceeded/i ->
        {:refused,
         %Refusal{
           reason: :quota,
           detail: detail,
           retriable?: true,
           retry_after_ms: reset_ms(message)
         }}

      message =~ ~r/rate limit|\b429\b|too many requests/i ->
        {:refused, %Refusal{reason: :rate_limit, detail: detail, retriable?: true}}

      message =~ ~r/not supported when using Codex with a ChatGPT account/i ->
        {:refused, %Refusal{reason: :authentication, detail: detail, retriable?: false}}

      true ->
        :not_a_refusal
    end
  end

  @units %{"day" => 86_400_000, "hour" => 3_600_000, "minute" => 60_000, "second" => 1_000}

  defp reset_ms(message) do
    with [_match, span] <- Regex.run(~r/try again in ([^.]+)/i, message),
         [_ | _] = parts <- Regex.scan(~r/(\d+)\s*(day|hour|minute|second)s?/i, span) do
      Enum.reduce(parts, 0, fn [_part, count, unit], total ->
        total + String.to_integer(count) * Map.fetch!(@units, String.downcase(unit))
      end)
    else
      _no_reset -> nil
    end
  end
end
