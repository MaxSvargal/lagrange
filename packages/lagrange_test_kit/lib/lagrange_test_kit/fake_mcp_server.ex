defmodule LagrangeTestKit.FakeMcpServer do
  @moduledoc """
  A stdio MCP server that answers from a script (`model-access/FR-074`): a
  real process speaking JSON-RPC a line at a time, for a declared server's
  tests.

  `script!/2` writes the script, a map of:

    * `"tools"` -- what `tools/list` answers, e.g. `[%{"name" => "render"}]`.
    * `"calls"` -- per tool name, `%{"text" => answer}`, plus `"stderr"` to
      write first, `"exit"` to exit with that status instead of answering,
      `"sleep_ms"` to wait first.

  The server appends every line it reads to the script's `stdin` file and
  writes its environment, as JSON, to the `env` file, which `stdin/1` and
  `env/1` read back. `spec/2` is the `Lagrange.Engine.McpServer.spec/1`
  answer that runs it.
  """

  @program ~S"""
  [script] = System.argv()
  config = script |> File.read!() |> :json.decode()
  File.write!(config["env"], :json.encode(Map.new(System.get_env())))

  reply = fn id, result ->
    IO.write([:json.encode(%{"jsonrpc" => "2.0", "id" => id, "result" => result}), "\n"])
  end

  answer = fn
    %{"id" => id, "method" => "initialize"} ->
      reply.(id, %{
        "protocolVersion" => "2025-06-18",
        "capabilities" => %{"tools" => %{}},
        "serverInfo" => %{"name" => "fake", "version" => "1"}
      })

    %{"id" => id, "method" => "tools/list"} ->
      reply.(id, %{"tools" => config["tools"] || []})

    %{"id" => id, "method" => "tools/call", "params" => %{"name" => name}} ->
      call = get_in(config, ["calls", name]) || %{}
      if call["stderr"], do: IO.write(:stderr, call["stderr"])
      if call["sleep_ms"], do: Process.sleep(call["sleep_ms"])
      if call["exit"], do: System.halt(call["exit"])
      reply.(id, %{"content" => [%{"type" => "text", "text" => call["text"] || ""}]})

    %{"id" => id} ->
      IO.write([
        :json.encode(%{
          "jsonrpc" => "2.0",
          "id" => id,
          "error" => %{"code" => -32601, "message" => "unknown method"}
        }),
        "\n"
      ])

    _notification ->
      :ok
  end

  IO.stream(:stdio, :line)
  |> Enum.each(fn line ->
    File.write!(config["stdin"], line, [:append])
    answer.(:json.decode(String.trim(line)))
  end)
  """

  @doc "Writes `script` under `dir`; answers its path."
  @spec script!(Path.t(), map()) :: Path.t()
  def script!(dir, script) when is_map(script) do
    File.mkdir_p!(dir)
    path = Path.join(dir, "fake-mcp-script.json")

    script =
      Map.merge(
        %{
          "stdin" => Path.join(dir, "fake-mcp-stdin.log"),
          "env" => Path.join(dir, "fake-mcp-env.json")
        },
        script
      )

    File.write!(path, JSON.encode!(script))
    path
  end

  @doc "The spec that runs the fake on `script`; `extra` is merged over it."
  @spec spec(Path.t(), map()) :: map()
  def spec(script, extra \\ %{}) do
    dir = Path.dirname(script)

    Map.merge(
      %{
        command: System.find_executable("elixir"),
        args: ["--erl", "+fnu", program!(), script],
        env: [{"PATH", System.get_env("PATH", "/usr/bin:/bin")}],
        read: [],
        write: [dir],
        network: :none,
        timeout: 10_000
      },
      extra
    )
  end

  @doc "Each JSON-RPC request the fake read, decoded, in order."
  @spec stdin(Path.t()) :: [map()]
  def stdin(script) do
    case File.read(read_script(script)["stdin"]) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      {:error, :enoent} -> []
    end
  end

  @doc "The environment the fake started with."
  @spec env(Path.t()) :: %{String.t() => String.t()}
  def env(script),
    do: script |> read_script() |> Map.fetch!("env") |> File.read!() |> JSON.decode!()

  defp read_script(script), do: script |> File.read!() |> JSON.decode!()

  defp program! do
    path = Path.join(System.tmp_dir!(), "lagrange-fake-mcp-#{:erlang.phash2(@program)}.exs")
    unless File.exists?(path), do: File.write!(path, @program)
    path
  end
end
