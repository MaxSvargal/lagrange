defmodule Lagrange.Loop.CheckinTickTest do
  # protects: coding-loop/FR-12412 one check-in names all a tick acts on:
  # hand-backs, the lane queue, each host's version, the last full check of
  # main and the open orchestrator items, each section short.
  # protects: coding-loop/FR-12421 a check-in lists the seats' holders and the
  # waiting runs with their refusals, and says when that does not read.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the command runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Checkin
  alias Lagrange.Loop.Store.Item

  setup %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    mirror = Path.join(dir, "shop.git")
    git!(dir, ["clone", "-q", "--bare", root, mirror])
    reports = Path.join(dir, "reports")
    File.mkdir_p!(reports)
    {:ok, root: root, mirror: mirror, reports: reports}
  end

  defp commit!(root, branch, name) do
    git!(root, ["checkout", "-q", "-B", branch])
    write!(root, name, name)
    git!(root, ["add", name])
    git!(root, ["commit", "-q", "-m", name])
    commit(root, "HEAD")
  end

  defp report!(dir, name, text), do: File.write!(Path.join(dir, name <> ".report"), text)

  defp verdict_row(gate, commit, status) do
    JSON.encode!(%{
      row: "verdict",
      id: "#{gate}:#{commit}",
      repo: "shop",
      gate: gate,
      commit: commit,
      status: status,
      ended_at: "2026-12-29T04:00:00Z"
    })
  end

  defp stream!(dir, rows) do
    path = Path.join([dir, "verdicts", "stream.jsonl"])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Enum.map(rows, &[&1, "\n"]))
  end

  defp checkin(root, args \\ []) do
    File.cd!(root, fn ->
      capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["checkin" | args]) end)
    end)
  end

  defp section(out, name) do
    out
    |> String.split("\n")
    |> Enum.drop_while(&(&1 != name <> ":"))
    |> Enum.drop(1)
    |> Enum.take_while(&String.starts_with?(&1, "  "))
  end

  defp lane_gate!(dir, script) do
    path = Path.join(dir, "lagrange-lane-gate")
    File.write!(path, "#!/bin/sh\n" <> script)
    File.chmod!(path, 0o755)
    path
  end

  defp opts(dir, extra),
    do: Keyword.merge([state_dir: Path.join(dir, "state"), load: fn -> 1.0 end, cpus: 4], extra)

  @tag scenario: "coding-loop/FR-12412/S1"
  test "a check-in names what a tick acts on", %{dir: dir} = ctx do
    %{root: root, mirror: mirror, reports: reports} = ctx
    old = commit(root, "main")
    landed = commit!(root, "lane/landed", "landed.txt")
    git!(root, ["checkout", "-q", "main"])
    git!(root, ["merge", "-q", "--ff-only", "lane/landed"])
    open = commit!(root, "lane/open", "open.txt")
    git!(root, ["checkout", "-q", "main"])
    git!(root, ["push", "-q", mirror, "main", "lane/landed", "lane/open"])

    report!(reports, "landed", "landed-READY #{old}\nlanded-DONE #{landed}\n")
    report!(reports, "open", "open-READY #{landed}\nopen-DONE #{String.slice(open, 0, 12)}\n")
    report!(reports, "rebased", "rebased-DONE #{open}\nrebased-LANDED #{landed}\n")
    report!(reports, "working", "nothing handed back\n")
    File.write!(Path.join(dir, "queue.txt"), "# next\nlane-a brief-a\nlane-b\n\nlane-c\n")

    stream!(dir, [
      verdict_row("green-full", old, "green"),
      verdict_row("green-full", landed, "red"),
      verdict_row("converge", old, "green"),
      verdict_row("converge", landed, "red")
    ])

    File.write!(
      Path.join(dir, "no_loop_host.exs"),
      inspect(
        lane_reports: reports,
        lane_queue: Path.join(dir, "queue.txt"),
        mirrors: [mirror]
      )
    )

    lane_gate!(
      dir,
      "echo '{\"repo\":\"shop\",\"seats\":1,\"free\":1,\"holders\":[],\"waiting\":[]}'\n"
    )

    LagrangeTestKit.Env.with_env(%{"PATH" => dir <> ":" <> System.get_env("PATH", "")})
    out = checkin(root)

    assert section(out, "hand-backs") == ["  open #{String.slice(open, 0, 12)}"]
    assert section(out, "lane queue") == ["  lane-a", "  lane-b", "  lane-c"]

    assert section(out, "hosts") == [
             "  loop host shop #{old} 1 behind main, last red #{landed}"
           ]

    assert section(out, "full check") == ["  shop #{landed} red at 2026-12-29T04:00:00Z"]
    refute out =~ "unread:"
  end

  @tag scenario: "coding-loop/FR-12412/S2"
  test "a long list stays short and the JSON holds all of it", %{dir: dir, root: root} do
    seats = Path.join(dir, "seats")
    File.mkdir_p!(seats)
    {dead, 0} = System.cmd("sh", ["-c", "echo $$"])

    files =
      for n <- 1..17 do
        path = Path.join(seats, "heavy-#{47_000 + n}")
        File.write!(path, JSON.encode!(%{"pid" => String.trim(dead)}))
        path
      end

    for n <- 1..45, addressee <- ["orchestrator", "person"] do
      Ash.create!(
        Item,
        %{repo_root: root, kind: "alert", addressee: addressee, key: "k#{n}", reason: "r#{n}"},
        action: :open
      )
    end

    report = Checkin.run(opts(dir, seat_files: files))
    out = Checkin.format(report)

    assert out =~ ~r/^dead holders: 17$/m
    refute out =~ "heavy-47001"
    rows = section(out, "orchestrator items (45)")
    assert length(rows) == 21
    assert hd(rows) =~ "k45: r45"
    assert List.last(rows) == "  25 more"

    json = report |> JSON.encode!() |> JSON.decode!()
    assert length(json["items"]) == 45
    assert length(json["holders"]) == 17
  end

  @tag scenario: "coding-loop/FR-12421/S1"
  test "a check-in lists the seat queue of each mirror's repository", ctx do
    row = %{
      repo: "shop",
      seats: 2,
      free: 1,
      holders: [%{seat: 1, gate: "precommit", class: "lane", tree: "abc", seconds: 7200}],
      waiting: [
        %{
          place: 1,
          gate: "mix test",
          class: "lane",
          tree: "def",
          seconds: 130,
          resource: "memory",
          reason: "MemAvailable 100 MB under the floor 200 MB"
        }
      ]
    }

    gate =
      lane_gate!(ctx.dir, """
      [ "$*" = "shop queue --json" ] || exit 9
      cat <<'JSON'
      #{JSON.encode!(row)}
      JSON
      """)

    report = Checkin.run(opts(ctx.dir, mirrors: [ctx.mirror], lane_gate: gate))

    assert section(Checkin.format(report), "seats of shop (1 of 2 free, 1 waiting)") == [
             "  seat 1 precommit lane abc 120 min",
             "  wait 1 mix test lane def 2 min, memory: MemAvailable 100 MB under the floor 200 MB"
           ]

    assert [%{"holders" => [_], "waiting" => [_]}] = report["seats"]
    assert report["unread"] == []
  end

  @tag scenario: "coding-loop/FR-12421/S2"
  test "a seat queue that does not read is one line, a repository with no seats none", ctx do
    read = fn gate ->
      report = Checkin.run(opts(ctx.dir, mirrors: [ctx.mirror], lane_gate: gate))
      {report["seats"], for(u <- report["unread"], do: {u["source"], u["path"], u["reason"]})}
    end

    assert read.(lane_gate!(ctx.dir, "echo 'no such gate' >&2\nexit 2\n")) ==
             {[], [{"seat queue", "shop", "exit 2: no such gate"}]}

    none = "echo 'no x.env; shop has no lane-gate seats on this host' >&2\nexit 2\n"
    assert read.(lane_gate!(ctx.dir, none)) == {[], []}
    assert read.(Path.join(ctx.dir, "absent")) == {[], []}
  end

  @tag scenario: "coding-loop/FR-12412/S3"
  test "a verdict stream that does not read is one line", %{dir: dir, root: root} do
    stream = Path.join([dir, "verdicts", "stream.jsonl"])
    File.mkdir_p!(stream)
    File.write!(Path.join(dir, "queue.txt"), "lane-a\n")

    File.write!(
      Path.join(dir, "no_loop_host.exs"),
      inspect(lane_queue: Path.join(dir, "queue.txt"))
    )

    out = checkin(root)

    assert Regex.scan(~r/^unread: .*/m, out) == [["unread: verdicts #{stream} (eisdir)"]]
    assert section(out, "lane queue") == ["  lane-a"]
    assert out =~ ~r/^orchestrator items \(0\): none$/m
  end
end
