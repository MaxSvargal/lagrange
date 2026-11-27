defmodule Lagrange.Loop.Mcp do
  @moduledoc """
  The loop's MCP server on standard input and output (`coding-loop/FR-009`):
  one JSON-RPC message per line, each tool one `mix lagrange.loop` command
  run as the command line runs it, with the arguments after the command.
  Its acts are recorded on the `mcp` surface. While `serve/1` runs it holds
  a `Lagrange.Loop.Store.Presence` row, and `present/1` counts a row only
  while its process lives.

  A tool's failure is a result marked `isError`, never a JSON-RPC error, as
  in `Lagrange.Engine.Mcp`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Orchestrator
  alias Lagrange.Loop.Store.Presence

  @protocol "2025-06-18"

  @tools [
    {"status",
     "this repository's runs, holds, inbox, figures, host profile and orchestrator presence"},
    {"inbox",
     "[--for person|orchestrator] [--wait SECONDS]: what waits on a decision, and on whom; --wait first blocks until a new item opens"},
    {"log", "a loop's runs, steps and verdicts; --person NAME for what NAME did; --staging"},
    {"answer", "RUN TEXT: answers a parked task's ask"},
    {"decide", "ITEM ANSWER: decides an inbox item or a run's ask, once"},
    {"escalate", "ITEM: addresses an undecided item to the person"},
    {"approve", "CHANGE...: one approval commit"},
    {"priority", "CHANGE N|none [--rev R]: the order of startable changes"},
    {"pause",
     "holds every start; --staging, --unprioritized or --steward for those only; --change NAME [--lifts COND] stops and holds one change until COND (landed:, handed_back:, at: or person:)"},
    {"stop",
     "--loop ID [--reason TEXT] [--release] [--hold CHANGE]: stops one live loop and keeps its work"},
    {"resume",
     "lifts a hold; --staging, --unprioritized, --steward, --stream NAME, --change NAME"},
    {"deploy", "--staging: the stable base head to staging now"},
    {"limits", "the most loops that run at once; --turns N|none --rev R sets it"},
    {"plan", "CHANGE [--note TEXT]: runs a plan run of CHANGE now"},
    {"run", "CHANGE...: one line of changes, in order; --dry-run for the plan only"},
    {"watch", "starts loops and plan runs as the base allows; --once reads the base once"},
    {"roadmap", "the roadmap; --json"},
    {"metrics", "figures per day; --weeks N, --by-change, --days N, --json"},
    {"prepared", "what preparing a checkout cost; --days N, --json"},
    {"gc", "removes what ended runs left behind; --dry-run, --rehearsals"},
    {"react", "acts on the host's new verdict rows, then checks for an idle red"},
    {"steward", "one pass of the steward over its policy file"},
    {"claim", "CHANGE: keeps the loop off CHANGE for this branch"},
    {"release", "CHANGE [--force]: drops the claim on CHANGE"},
    {"record_turn", "TRANSCRIPT NAME: a CLI transcript as a turn fixture"},
    {"rehearse", "CHANGE... [--on HOST] | --stale: one real turn on a scratch repo"},
    {"ledger",
     "put KIND KEY TEXT [--rev R] | done KIND KEY | list | repeats [--days N] [--json]: the orchestrator ledger"},
    {"brief",
     "--orchestrator [--opening] [--json] [--read-only]: the one picture every client reads; --opening adds hosts, metrics, observations, proposals, questions and unfinished work"},
    {"handoff", "--check ... | --reason R --next TEXT: hands this client off"},
    {"window",
     "open | close [--note TEXT] | --check [--compacted] [--context-tokens N]: the orchestrator's window, its review and the next"},
    {"reap", "--loop RUN: ends the processes RUN's turns left under a pool user"},
    {"state",
     "classes | check | memory --dir PATH: the classes of orchestration state, the check of their writers, the project facts in memory"},
    {"view", "decisions|queue [--out PATH] | --check [--dir DIR]: the view files of the ledger"},
    {"import", "decisions PATH: imports a decision log file into the ledger once"},
    {"hosts",
     "[--json] | add NAME SSH_TARGET --dir PATH [--default] | check [NAME] [--json] | remove NAME: the person's loop hosts of this product"},
    {"raise",
     "DEP [--to SHA]: a lane that raises this checkout's pin of DEP and hands it on when green"}
  ]

  @doc "The tool names, one per `mix lagrange.loop` command but `mcp` and `setup`."
  @spec tools() :: [String.t()]
  def tools, do: Enum.map(@tools, &elem(&1, 0))

  @doc """
  Serves until the input ends. Options: `:read` (a function returning the
  next line or `:eof`, default standard input), `:write` (a function of one
  output line, default standard output), `:root` (default the working
  directory) and `:runner`, options `answer` and `decide` pass to the run
  they resume.
  """
  @spec serve(keyword()) :: :ok
  def serve(opts \\ []) do
    device = Process.group_leader()
    read = Keyword.get(opts, :read, fn -> IO.read(device, :line) end)
    write = Keyword.get(opts, :write, &IO.write(device, &1))
    root = Keyword.get(opts, :root, File.cwd!())
    row = open(root)

    try do
      loop(read, write, Keyword.take(opts, [:runner]))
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
    do: result(id, %{"tools" => Enum.map(@tools, &definition/1)})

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

  defp definition({name, description}) do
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

  defp args(nil), do: []
  defp args(text) when is_binary(text), do: OptionParser.split(text)
  defp args(list) when is_list(list), do: Enum.map(list, &to_string/1)

  # The command runs as on the command line, its output captured. The
  # environment a command sets for its own process is restored after it.
  defp call(name, args, opts) do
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
        match?({_, 0}, System.cmd("kill", ["-0", row.os_pid], stderr_to_stdout: true))
    end
  end

  defp host do
    {:ok, name} = :inet.gethostname()
    List.to_string(name)
  end
end
