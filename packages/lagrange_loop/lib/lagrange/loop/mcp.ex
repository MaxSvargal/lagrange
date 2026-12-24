defmodule Lagrange.Loop.Mcp do
  @moduledoc """
  The loop's MCP server on standard input and output (`coding-loop/FR-009`):
  one JSON-RPC message per line, each tool one `mix lagrange.loop` command
  run as the command line runs it, with the arguments after the command.
  Its acts are recorded on the `mcp` surface. While `serve/1` runs it holds
  a `Lagrange.Loop.Store.Presence` row, and `present/1` counts a row only
  while its process lives.

  A host entry of another machine runs each tool there over SSH
  (`coding-loop/FR-10304`). Every answer is within `Lagrange.Loop.Bounded`
  (`coding-loop/FR-12244`). A tool's failure is a result marked `isError`, never a JSON-RPC error, as
  in `Lagrange.Engine.Mcp`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Bounded, Commands, Hosts, Orchestrator}
  alias Lagrange.Loop.Store.Presence

  @protocol "2025-06-18"

  @doc "The tool names, one per `mix lagrange.loop` command but `mcp` and `setup`."
  @spec tools() :: [String.t()]
  def tools, do: Enum.map(Commands.tools(), & &1.name)

  @doc """
  Serves until the input ends. Options: `:read` (a function returning the
  next line or `:eof`, default standard input), `:write` (a function of one
  output line, default standard output), `:root` (default the working
  directory), `:runner`, options `answer` and `decide` pass to the run
  they resume, and `:env` and `:host_cmd`, the hosts file's environment and
  the SSH runner of `Lagrange.Loop.Hosts.check/3`.
  """
  @spec serve(keyword()) :: :ok
  def serve(opts \\ []) do
    device = Process.group_leader()
    read = Keyword.get(opts, :read, fn -> IO.read(device, :line) end)
    write = Keyword.get(opts, :write, &IO.write(device, &1))
    root = Keyword.get(opts, :root, File.cwd!())
    row = open(root)

    try do
      loop(read, write, Keyword.take(opts, [:runner, :env, :host_cmd]) ++ [root: root])
    after
      Ash.destroy!(row)
    end
  end

  defp loop(read, write, opts) do
    case read.() do
      line when is_binary(line) ->
        case String.trim(line) do
          "" -> :ok
          text -> if answer = handle(text, opts), do: write.(JSON.encode!(answer) <> "\n")
        end

        loop(read, write, opts)

      _eof ->
        :ok
    end
  end

  @doc "The answer to one JSON-RPC line, or `nil` for a notification."
  @spec handle(String.t(), keyword()) :: map() | nil
  def handle(line, opts \\ []) do
    case JSON.decode(line) do
      {:ok, %{"id" => id, "method" => method} = request} ->
        respond(id, method, Map.get(request, "params") || %{}, opts)

      {:ok, %{"method" => _notification}} ->
        nil

      _unreadable ->
        %{
          "jsonrpc" => "2.0",
          "id" => nil,
          "error" => %{"code" => -32_700, "message" => "unreadable"}
        }
    end
  end

  defp respond(id, "initialize", params, _opts) do
    result(id, %{
      "protocolVersion" => Map.get(params, "protocolVersion", @protocol),
      "capabilities" => %{"tools" => %{}},
      "serverInfo" => %{"name" => "lagrange-loop", "version" => "1"}
    })
  end

  defp respond(id, "ping", _params, _opts), do: result(id, %{})

  defp respond(id, "tools/list", _params, _opts),
    do: result(id, %{"tools" => Enum.map(Commands.tools(), &definition/1)})

  defp respond(id, "tools/call", %{"name" => name} = params, opts) do
    arguments = Map.get(params, "arguments") || %{}

    if name in tools(),
      do: result(id, call(name, args(arguments["args"]), opts)),
      else: result(id, failure("there is no tool named #{name}"))
  end

  defp respond(id, method, _params, _opts),
    do: %{
      "jsonrpc" => "2.0",
      "id" => id,
      "error" => %{"code" => -32_601, "message" => "no method #{method}"}
    }

  defp definition(%{name: name} = row) do
    %{
      "name" => name,
      "description" => Commands.description(row),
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

  defp args(nil), do: []
  defp args(text) when is_binary(text), do: OptionParser.split(text)
  defp args(list) when is_list(list), do: Enum.map(list, &to_string/1)

  # A host entry of another machine runs the command there over SSH; else
  # it runs here as on the command line, its output captured. The
  # environment a command sets for its own process is restored after it.
  defp call(name, args, opts) do
    line = Enum.map_join([name | args], " ", &word/1)

    case remote(opts[:root] || File.cwd!(), opts) do
      nil ->
        name |> here(args, opts) |> bounded("mix lagrange.loop #{line}")

      host ->
        host
        |> on_host(name, args, opts)
        |> bounded("ssh #{host["ssh"]} \"#{remote_line(host, name, args)}\"")
    end
  end

  # `coding-loop/FR-12244`: `whole` is the shell command that prints it all.
  defp bounded(%{"content" => [%{"text" => text}]} = result, whole),
    do: %{result | "content" => [text(Bounded.text(text, whole))]}

  defp word(arg), do: if(arg =~ ~r/^[\w.\/:=,-]+$/, do: arg, else: shell(arg))

  defp remote_line(host, name, args) do
    "cd #{shell(host["dir"] || ".")} && mix lagrange.loop " <>
      Enum.map_join([name | args], " ", &shell/1)
  end

  defp remote(root, opts) do
    hosts = Hosts.list(root, Keyword.take(opts, [:env]))
    host = Enum.find(hosts, &(&1["default"] == true)) || List.first(hosts)
    if host && is_binary(host["ssh"]) && !local?(host["ssh"]), do: host
  end

  @doc """
  Whether the SSH target `ssh` is this machine: `localhost`, its host name,
  or a name or address that resolves to one of its interfaces.
  """
  @spec local?(String.t()) :: boolean()
  def local?(ssh) do
    name = ssh |> String.split("@") |> List.last() |> String.split(":") |> hd()
    name in ["localhost", "127.0.0.1", host()] or own_address?(name)
  end

  defp own_address?(name) do
    with {:ok, ip} <- :inet.getaddr(String.to_charlist(name), :inet),
         {:ok, interfaces} <- :inet.getifaddrs() do
      Enum.any?(interfaces, fn {_, opts} -> ip in Keyword.get_values(opts, :addr) end)
    else
      _ -> false
    end
  end

  defp on_host(host, name, args, opts) do
    cmd =
      Keyword.get(
        opts,
        :host_cmd,
        &Lagrange.Loop.Spawn.cmd(&1, &2, stderr_to_stdout: true, deadline: 60_000)
      )

    line = remote_line(host, name, args)

    case cmd.("ssh", ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host["ssh"], line]) do
      {out, 0} ->
        %{"content" => [text(out)]}

      {out, 255} ->
        failure(
          "host #{host["name"]} (#{host["ssh"]}) is not reachable: #{out}" <>
            "no answer from this machine: its loop store is local and stale\n"
        )

      {out, code} ->
        %{"content" => [text(out <> "exit status #{code}\n")]}
    end
  end

  defp shell(value), do: "'" <> String.replace(value, "'", "'\\''") <> "'"

  defp here(name, args, opts) do
    {:ok, io} = StringIO.open("")
    leader = Process.group_leader()
    actor = System.get_env("GATEHOUSE_ACTOR")
    Process.group_leader(self(), io)

    outcome =
      try do
        Mix.Tasks.Lagrange.Loop.command([name | args], surface: "mcp", runner: opts[:runner])
        :ok
      rescue
        error -> {:error, Exception.message(error)}
      catch
        :exit, {:shutdown, code} when is_integer(code) -> {:exit, code}
        :exit, reason -> {:error, "#{name} exited: #{inspect(reason)}"}
      after
        Process.group_leader(self(), leader)
        restore("GATEHOUSE_ACTOR", actor)
      end

    {_input, output} = StringIO.contents(io)
    StringIO.close(io)

    case outcome do
      :ok -> %{"content" => [text(output)]}
      {:exit, code} -> %{"content" => [text(output <> "exit status #{code}\n")]}
      {:error, reason} -> failure(output <> reason)
    end
  end

  defp restore(name, nil), do: System.delete_env(name)
  defp restore(name, value), do: System.put_env(name, value)

  defp failure(text), do: %{"content" => [text(text)], "isError" => true}
  defp text(text), do: %{"type" => "text", "text" => text}
  defp result(id, result), do: %{"jsonrpc" => "2.0", "id" => id, "result" => result}

  defp open(root) do
    prune()

    Ash.create!(
      Presence,
      %{
        repo_root: root,
        host: host(),
        os_pid: System.pid(),
        pid: List.to_string(:erlang.pid_to_list(self())),
        person: Orchestrator.person()
      },
      action: :open
    )
  end

  # The rows this host's dead servers left.
  defp prune do
    for row <- Ash.read!(Presence), not alive?(row), do: Ash.destroy!(row)
  end

  @doc """
  The servers of `root` whose process lives, oldest first. A row of another
  host cannot be checked from here and counts as live.
  """
  @spec present(Path.t()) :: [struct()]
  def present(root) do
    Presence
    |> Ash.Query.filter(repo_root == ^root)
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!()
    |> Enum.filter(&alive?/1)
  end

  @doc "The `status` line of the servers of `root`."
  @spec line(Path.t()) :: String.t()
  def line(root) do
    case present(root) do
      [] ->
        "orchestrator: none"

      rows ->
        "orchestrator: present (#{rows |> Enum.map(& &1.person) |> Enum.uniq() |> Enum.join(", ")})"
    end
  end

  defp alive?(%{host: host} = row) do
    cond do
      host != host() ->
        true

      row.os_pid == System.pid() ->
        Process.alive?(:erlang.list_to_pid(String.to_charlist(row.pid)))

      true ->
        match?(
          {_, 0},
          Lagrange.Loop.Spawn.cmd("kill", ["-0", row.os_pid],
            stderr_to_stdout: true,
            deadline: 10_000
          )
        )
    end
  end

  defp host do
    {:ok, name} = :inet.gethostname()
    List.to_string(name)
  end
end
