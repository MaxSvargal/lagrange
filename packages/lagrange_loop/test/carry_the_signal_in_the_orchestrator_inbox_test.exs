defmodule Lagrange.Loop.CarryTheSignalInTheOrchestratorInboxTest do
  # protects: coding-loop/FR-10300 a repeated alert is one item that counts its
  # repeats and closes when its condition clears; coding-loop/FR-10301 a
  # flow-stopping class is critical, listed, waited on and briefed first;
  # coding-loop/FR-10302 the person's items go to the orchestrator only under
  # the estate's delegation; coding-loop/FR-10303 wait, notice and run_ended
  # items expire after 48 h; coding-loop/FR-10304 the MCP server answers from
  # the host entry over SSH, never silently from the local store. Plain
  # ExUnit: each check drives store rows, a health pass or the MCP protocol.
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Decide, HealthPass, Inbox, Mcp, Orchestrator, Repo}
  alias Lagrange.Loop.HealthPass.Units
  alias Lagrange.Loop.Store.{Hold, Item, Loop, TaskRun}

  @t0 ~U[2026-12-19 03:00:00Z]

  defp at(minutes), do: DateTime.add(@t0, minutes * 60)

  defp steward_log!(path, failed, ok \\ []) do
    rows =
      for {m, result} <- Enum.map(failed, &{&1, "failed: no model runner"}) ++ ok do
        Enum.join(
          [
            DateTime.to_iso8601(at(m)),
            "steward",
            "lagrange",
            "result answer: #{result}",
            "trigger ask:1; policy entry answer-overflow",
            "trigger row ask:1; Acted-By: steward",
            "answer the run again"
          ],
          "\t"
        )
      end

    File.write!(
      path,
      Enum.join(["date\tsession\trepo\twhat\twhy\tevidence\tundo" | rows], "\n") <> "\n"
    )
  end

  defp item!(root, attrs),
    do:
      Ash.create!(
        Item,
        Map.merge(%{repo_root: root, addressee: "orchestrator", reason: "r"}, attrs),
        action: :open
      )

  defp aged!(item, hours) do
    at = DateTime.add(DateTime.utc_now(), -hours * 3600)
    Repo.query!("update items set inserted_at = $1 where id = $2", [at, Ecto.UUID.dump!(item.id)])
    item
  end

  defp alerts(root), do: for(i <- Inbox.items(root), i.kind == "alert", do: i)

  @tag scenario: "coding-loop/FR-10300/S1"
  test "two passes with different timings keep one counted item, closed when it clears",
       %{dir: dir} do
    root = repo!(dir, %{})
    log = Path.join(dir, "decisions.tsv")
    steward_log!(log, 1..5)

    HealthPass.run(root, log: log, units: nil, now: at(10), config: [])
    second = HealthPass.run(root, log: log, units: nil, now: at(70), config: [])

    assert second.opened == []
    assert [item] = alerts(root)
    assert item.key == "alert:steward:failing"
    assert item.seen == 2
    assert item.last_seen_at

    steward_log!(log, 1..5, [{80, "ok: answered"}])
    HealthPass.run(root, log: log, units: nil, now: at(90), config: [])
    assert alerts(root) == []
  end

  @tag scenario: "coding-loop/FR-10300/S2"
  test "an opened key raised again counts on the open item", %{dir: dir} do
    root = Path.join(dir, "repo")
    attrs = %{kind: "alert", addressee: "orchestrator", reason: "first", key: "land_ratio:repo"}

    first = Inbox.open(root, attrs)
    again = Inbox.open(root, %{attrs | reason: "second"})

    assert again.id == first.id
    assert again.seen == 2
    assert [_] = Inbox.rows(root)
  end

  @tag scenario: "coding-loop/FR-10301/S1"
  test "flow-stopping classes are critical; --critical lists only them", %{dir: dir} do
    root = Path.join(dir, "repo")

    for key <- ~w(pin:main land_ratio:resher stall:resher alert:stuck:u:x alert:idle:178),
        do: item!(root, %{kind: "alert", key: key})

    item!(root, %{kind: "alert", key: "alert:disk:/srv"})
    item!(root, %{kind: "notice", reason: "a notice"})

    severities = Map.new(Inbox.rows(root), &{&1.key, &1.severity})
    assert severities["pin:main"] == "critical"
    assert severities["alert:disk:/srv"] == "normal"
    assert severities[nil] == "normal"

    critical = for e <- Inbox.entries(root, []), e.severity == "critical", do: e
    assert length(critical) == 5
  end

  @tag scenario: "coding-loop/FR-10301/S2"
  test "a critical wait returns at once on a new critical item, not on a normal one",
       %{dir: dir} do
    root = Path.join(dir, "repo")

    waiter =
      Task.async(fn ->
        Inbox.wait_from(root, "orchestrator", 20, client: "t", critical: true, poll_ms: 50)
      end)

    Process.sleep(300)
    item!(root, %{kind: "alert", key: "alert:disk:/srv"})
    Process.sleep(300)
    item!(root, %{kind: "alert", key: "pin:main", reason: "settings unreadable"})

    assert [%{key: "pin:main"}] = Task.await(waiter, 5_000)
  end

  @tag scenario: "coding-loop/FR-10301/S3"
  test "the brief prints the open critical items first", %{dir: dir} do
    root = repo!(dir, %{})
    Inbox.open(root, %{kind: "notice", addressee: "orchestrator", reason: "a notice"})

    Inbox.open(root, %{
      kind: "land_ratio",
      addressee: "orchestrator",
      reason: "0 landed of 15 converged in 6 h",
      key: "land_ratio:resher"
    })

    body = Orchestrator.brief(root).body
    assert body =~ ~r/^critical:\n  land_ratio:resher: 0 landed of 15 converged/m
    {critical, _} = :binary.match(body, "critical:")
    {loops, _} = :binary.match(body, "loops:")
    assert critical < loops
  end

  describe "coding-loop/FR-10302 delegation" do
    setup %{dir: dir} do
      root = Path.join(dir, "product")
      File.mkdir_p!(root)
      {_, 0} = System.cmd("git", ["init", "-q", root])
      {top, 0} = System.cmd("git", ["-C", root, "rev-parse", "--show-toplevel"])
      Gatehouse.Config.put_scoped(:estate_host_copy, Path.join(dir, "etc/platform.exs"))
      Gatehouse.Config.put_scoped(:env, %{"XDG_CONFIG_HOME" => Path.join(dir, "xdg")})
      %{root: root, top: String.trim(top)}
    end

    defp estate!(dir, top, delegate) do
      file = Path.join(dir, "platform.exs")

      File.write!(file, """
      %{
        version: 1,
        hosts: %{"h" => [address: "a", user: "u"]},
        repos: %{"product" => [role: :product, dir: #{inspect(top)}#{delegate}]}
      }
      """)

      Gatehouse.Config.put_scoped(:env, %{
        "XDG_CONFIG_HOME" => Path.join(dir, "xdg"),
        "LAGRANGE_ESTATE" => file
      })
    end

    @tag scenario: "coding-loop/FR-10302/S1"
    test "under the grant the orchestrator lists and decides the person's item", ctx do
      estate!(ctx.dir, ctx.top, ", person_delegate: [to: :orchestrator, grant: 13]")
      item = item!(ctx.root, %{kind: "question", addressee: "person", reason: "keep it?"})

      assert Inbox.addressees(ctx.root, "orchestrator") == ["orchestrator", "person"]

      assert {:ok, :decided, _} =
               Decide.decide(ctx.root, {:item, item.id}, "keep it", by: :orchestrator)

      assert %{decision: "keep it", decided_by: "orchestrator (delegated, grant 13)"} =
               Ash.get!(Item, item.id)
    end

    @tag scenario: "coding-loop/FR-10302/S2"
    test "without the setting the person's item stays the person's", ctx do
      estate!(ctx.dir, ctx.top, "")
      item = item!(ctx.root, %{kind: "question", addressee: "person", reason: "keep it?"})

      assert Inbox.addressees(ctx.root, "orchestrator") == ["orchestrator"]

      assert {:error, refused} =
               Decide.decide(ctx.root, {:item, item.id}, "keep it", by: :orchestrator)

      assert refused =~ "addressed to the person"
      assert %{decision: nil} = Ash.get!(Item, item.id)
    end
  end

  @tag scenario: "coding-loop/FR-10303/S1"
  test "wait, notice, run_ended and oom_killed items older than 48 h close as expired", %{
    dir: dir
  } do
    root = Path.join(dir, "repo")
    for kind <- ~w(wait notice run_ended oom_killed), do: aged!(item!(root, %{kind: kind}), 49)
    young = item!(root, %{kind: "wait"})
    alert = aged!(item!(root, %{kind: "alert", key: "pin:main"}), 49)

    assert Inbox.expire() == 4
    assert Enum.map(Inbox.rows(root), & &1.id) |> Enum.sort() == Enum.sort([young.id, alert.id])

    assert Item
           |> Ash.Query.filter(repo_root == ^root and not is_nil(closed_at))
           |> Ash.read!()
           |> Enum.all?(&(&1.closed_as == "expired"))

    assert Inbox.expire() == 0
  end

  test "a build is no finding where this machine is a check host; else it names the host",
       %{dir: dir} do
    root = repo!(dir, %{})
    units = Path.join(dir, "units")
    File.mkdir_p!(units)
    File.write!(Path.join(units, "builds-host.txt"), "build 101 300 dev1 /w\n")
    File.write!(Path.join(units, "seats-host.txt"), "free lagrange 3 16\n")
    probe = &File.write!(Path.join(units, "checkhost-#{&1}.txt"), "t 0 ok - 0 3\n")

    findings = fn ->
      for f <- HealthPass.run(root, units: units, config: []).findings,
          f.key in ["build:130", "agents-host:build"],
          into: %{},
          do: {f.key, f.act}
    end

    probe.("gate@check.invalid")

    assert %{"build:130" => _, "agents-host:build" => act} = findings.()
    assert act == "route it to the check host gate@check.invalid and stop it here"

    probe.("gate@127.0.0.1")
    assert {_, true} = Units.check_hosts(units)
    assert findings.() == %{}
  end

  test "an item whose condition is over is cleared by the health pass, whoever it is addressed to",
       %{dir: dir} do
    root = repo!(dir, %{}, files: %{"openspec/changes/archive/2026-12-01-gone/tasks.md" => ""})

    held =
      Ash.create!(Hold, %{repo_root: root, target: "change:a", reason: "r", by: "machine"},
        action: :place
      )

    lifted =
      Ash.create!(Hold, %{repo_root: root, target: "change:b", reason: "r", by: "machine"},
        action: :place
      )

    Ash.update!(lifted, %{lifted_by: "test"}, action: :lift)

    overdue = fn hold, to ->
      item!(root, %{kind: "hold:overdue", addressee: to, data: %{"hold" => hold.id}})
    end

    loop = Ash.create!(Loop, %{repo_root: root, changes: ["a"]}, action: :start)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "a", task: "1.1", branch: "b"},
        action: :start
      )

    Ash.update!(run, %{ask: "which one?"}, action: :park)
    [asked] = for i <- Inbox.rows(root), i.kind == "raised", do: i

    kept = [
      asked,
      overdue.(held, "orchestrator"),
      item!(root, %{kind: "failed", change: "open"}),
      item!(root, %{kind: "question", change: "gone"})
    ]

    over = [
      overdue.(lifted, "orchestrator"),
      overdue.(lifted, "person"),
      item!(root, %{kind: "raised", key: "raised:x:1.1:1"}),
      item!(root, %{kind: "failed", change: "gone"}),
      item!(root, %{kind: "failed", change: "gone", addressee: "person"})
    ]

    HealthPass.run(root, units: nil, config: [])

    open = for i <- Inbox.rows(root), i.kind != "alert", do: i.id
    assert Enum.sort(open) == Enum.sort(Enum.map(kept, & &1.id))
    assert Enum.all?(over, &(Ash.get!(Item, &1.id).closed_as == "cleared"))
  end

  defp rpc(opts, tool, args) do
    line =
      JSON.encode!(%{
        jsonrpc: "2.0",
        id: 1,
        method: "tools/call",
        params: %{name: tool, arguments: %{args: args}}
      })

    Mcp.handle(line, opts)["result"]
  end

  @tag scenario: "coding-loop/FR-10304/S1"
  test "a tool call runs on the host entry over SSH", %{dir: dir} do
    test = self()

    ssh = fn "ssh", args ->
      send(test, {:ssh, args})
      {"orchestrator\talert\t\tpin:main\n", 0}
    end

    result =
      rpc(
        [root: dir, env: %{"LAGRANGE_HOSTS" => "gate=gate@far.example:/srv/loop"}, host_cmd: ssh],
        "inbox",
        ["--for", "orchestrator", "--critical"]
      )

    assert [%{"text" => "orchestrator\talert\t\tpin:main\n"}] = result["content"]
    assert_received {:ssh, args}
    assert "gate@far.example" in args

    assert List.last(args) ==
             "cd '/srv/loop' && mix lagrange.loop 'inbox' '--for' 'orchestrator' '--critical'"
  end

  @tag scenario: "coding-loop/FR-10304/S2"
  test "an unreachable host says the local store is stale, never answers from it",
       %{dir: dir} do
    ssh = fn "ssh", _args -> {"ssh: connect to host far.example: timed out\n", 255} end

    result =
      rpc(
        [root: dir, env: %{"LAGRANGE_HOSTS" => "gate=gate@far.example:/srv/loop"}, host_cmd: ssh],
        "inbox",
        []
      )

    assert result["isError"] == true
    assert [%{"text" => text}] = result["content"]
    assert text =~ "host gate (gate@far.example) is not reachable"
    assert text =~ "local and stale"
  end
end
