# protects: coding-loop/FR-2106 a turn whose stream ends in an API error before any tool call
# because the machine reached no API is the machine's failure: parked, not charged, every
# account held and one alert; coding-loop/FR-2107 the start's sign-in check also proves egress
# through the turn's environment and refuses the start with one alert when no account reaches it.
defmodule Lagrange.Loop.NoEgressTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, HostProfile, Inbox, LimitHold, Runner}
  alias Lagrange.Loop.Agent.{Cli, Stream}

  @blocked "API Error: Request blocked before it reached Anthropic's API (HTTP 403). " <>
             "The network this request came from isn't allowed"

  defp stream(text, tools \\ []) do
    content =
      [%{"type" => "text", "text" => text}] ++
        for(name <- tools, do: %{"type" => "tool_use", "id" => "t-" <> name, "name" => name})

    [
      %{"type" => "system", "subtype" => "init", "session_id" => "s1"},
      %{
        "type" => "assistant",
        "session_id" => "s1",
        "message" => %{
          "id" => "m1",
          "usage" => %{"input_tokens" => 0, "output_tokens" => 0},
          "content" => content
        }
      },
      %{
        "type" => "result",
        "subtype" => "success",
        "is_error" => true,
        "result" => text,
        "session_id" => "s1"
      }
    ]
  end

  defp cli!(dir, events) do
    lines =
      Enum.map_join(events, "\n", &"echo '#{String.replace(JSON.encode!(&1), "'", "'\\''")}'")

    path = Path.join(dir, "claude")
    File.write!(path, "#!/bin/sh\ncat > /dev/null\n" <> lines <> "\nexit 1\n")
    File.chmod!(path, 0o755)
    path
  end

  defp request(cwd),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: cwd,
      model: [model: "haiku"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

  # A local HTTP listener that answers every request with `status`; its URL.
  defp answering(status) do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, reuseaddr: true])
    {:ok, port} = :inet.port(listen)

    spawn_link(fn -> serve(listen, status) end)
    "http://127.0.0.1:#{port}/"
  end

  defp serve(listen, status) do
    {:ok, socket} = :gen_tcp.accept(listen)
    _ = :gen_tcp.recv(socket, 0, 2_000)
    body = "status #{status}"

    :gen_tcp.send(
      socket,
      "HTTP/1.1 #{status} X\r\ncontent-length: #{byte_size(body)}\r\nconnection: close\r\n\r\n" <>
        body
    )

    :gen_tcp.close(socket)
    serve(listen, status)
  end

  # A port nothing listens on: the connection is refused.
  defp closed do
    {:ok, listen} = :gen_tcp.listen(0, [])
    {:ok, port} = :inet.port(listen)
    :gen_tcp.close(listen)
    "http://127.0.0.1:#{port}/"
  end

  defp signed_in!(dir) do
    path = Path.join(dir, "auth-claude")
    File.write!(path, ~s(#!/bin/sh\necho '{"loggedIn": true}'\n))
    File.chmod!(path, 0o755)
    path
  end

  describe "coding-loop/FR-2106/S1: a blocked network ends the turn as the machine's failure" do
    @describetag scenario: "coding-loop/FR-2106/S1"

    test "each machine-side API error before any tool call is no egress" do
      for text <- [
            @blocked,
            "API Error: Connection error.",
            "API Error: connect ECONNREFUSED 127.0.0.1:7897",
            "API Error: getaddrinfo ENOTFOUND api.anthropic.com",
            "API Error: proxy refused the CONNECT request"
          ] do
        assert Stream.no_egress(stream(text)) == text
      end
    end

    test "an error after a tool call, a limit and an answer are not no egress" do
      assert Stream.no_egress(stream(@blocked, ["Edit"])) == nil
      assert Stream.no_egress(stream("You've hit your usage limit")) == nil

      answered =
        stream("the connection refused message in lib/a.ex is fixed")
        |> List.update_at(2, &Map.put(&1, "is_error", false))

      assert Stream.no_egress(answered) == nil
    end

    test "the CLI ends such a turn as an error, not as a turn that moved no line", %{dir: dir} do
      cli = cli!(dir, stream(@blocked))
      assert Cli.turn(request(dir), executable: cli) == {:error, {:no_egress, @blocked}}
    end
  end

  describe "coding-loop/FR-2106/S2: the loop parks the run, holds every account and alerts once" do
    @describetag scenario: "coding-loop/FR-2106/S2"

    test "a turn that reached no API holds every account of the pool and starts no other",
         %{dir: dir} do
      path = Path.join(dir, "loop_host.exs")

      accounts = [
        [name: "dev1", dir: Path.join(dir, "a1")],
        [name: "dev2", dir: Path.join(dir, "a2")]
      ]

      File.write!(path, inspect(root: Path.join(dir, "host_root"), accounts: accounts))
      {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
      pool = Accounts.pool(profile)
      test = self()

      opts = [
        pool: pool,
        machine: {HostProfile.turns_dir(profile), 4},
        waiting: fn -> :ok end,
        limit_wait: 60,
        notify: &send(test, {:notify, &1})
      ]

      turned = fn _request ->
        send(test, :turned)
        {:error, {:no_egress, @blocked}}
      end

      assert Accounts.turn(request(dir), turned, opts) == {:error, {:no_egress, @blocked}}
      assert_received :turned
      assert_received {:notify, {:no_egress, @blocked, _until}}
      for a <- pool, do: assert(LimitHold.until(a.dir) != nil)

      assert {:error, {:limited, _}} = Accounts.turn(request(dir), turned, opts)
      refute_received :turned
    end

    test "the run parks as the machine's fault with one alert naming the error", %{dir: dir} do
      root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
      cli = cli!(dir, stream(@blocked))

      {{:ok, outcome, loop}, _} =
        run_loop(root, ["c"], [], agent: Cli, agent_opts: [executable: cli, egress: false])

      assert outcome == :waiting
      assert [%{state: :waiting, ask: "limit refused: " <> @blocked}] = runs(loop)

      assert [%{data: %{"cause" => "egress", "reason" => @blocked}}] =
               events(loop, "harness_fault")

      {:ok, host} = :inet.gethostname()
      key = "egress:#{host}"
      assert [notice] = Enum.filter(Inbox.items(root), &(&1.key == key))
      assert notice.addressee == "orchestrator"
      assert notice.reason =~ "isn't allowed"
      assert LimitHold.until(LimitHold.account()) != nil
    end
  end

  describe "coding-loop/FR-2107/S1: the sign-in check proves egress in the turn's environment" do
    @describetag scenario: "coding-loop/FR-2107/S1"

    test "a refused connection or a 403 is no egress, a 401 reaches the API", %{dir: dir} do
      cli = signed_in!(dir)

      assert {:error, refused} = Cli.auth_status(executable: cli, egress: closed())
      assert Cli.no_egress?(refused)
      assert refused =~ "HTTP 000"

      assert {:error, blocked} = Cli.auth_status(executable: cli, egress: answering(403))
      assert blocked =~ "HTTP 403"
      assert blocked =~ "status 403"

      assert Cli.auth_status(executable: cli, egress: answering(401)) == :ok
      assert Cli.auth_status(executable: cli, egress: false) == :ok
    end

    test "a user account proves egress as that user, through its helper", %{dir: dir} do
      cli = signed_in!(dir)
      sudo = Path.join(dir, "sudo")
      File.write!(sudo, "#!/bin/sh\nshift 3\nexec \"$@\"\n")
      File.chmod!(sudo, 0o755)
      check = [executable: cli, sudo: sudo, as: "dev2"]

      assert {:error, text} = Cli.auth_status([egress: answering(403)] ++ check)
      assert Cli.no_egress?(text)
      assert Cli.auth_status([egress: answering(401)] ++ check) == :ok
    end
  end

  describe "coding-loop/FR-2107/S2: no account reaching the API refuses the start" do
    @describetag scenario: "coding-loop/FR-2107/S2"

    test "the start is refused naming the egress, with one alert over two starts", %{dir: dir} do
      root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
      cli = signed_in!(dir)
      url = closed()

      start = fn ->
        Runner.run(root, ["c"],
          agent: Cli,
          agent_opts: [executable: cli, egress: url],
          preflight: [validate: fn _, _ -> :ok end, database: fn -> :ok end],
          prepare: false,
          worktrees: Path.join(dir, "worktrees")
        )
      end

      assert {:refused, reasons} = start.()
      assert Enum.any?(reasons, &(&1 =~ "reaches no API in its turn's environment"))
      refute Enum.any?(reasons, &(&1 =~ "not signed in"))
      assert {:refused, _} = start.()

      {:ok, host} = :inet.gethostname()
      assert [_one] = Enum.filter(Inbox.items(root), &(&1.key == "egress:#{host}"))
    end
  end
end
