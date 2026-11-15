# protects: coding-loop/FR-378 a rehearsal's scratch loop writes nothing into the host's loop
# database, and a scratch repository's row is refused outside the rehearsal sandbox;
# coding-loop/FR-379 `gc --rehearsals` removes the rows rehearsals left before that.
# A rehearsal that ends failed, or whose sandbox is rolled back from inside, returns
# {:error, text} or raises the real reason instead of a MatchError.
defmodule Lagrange.Loop.RehearsalSandboxTest do
  use Lagrange.Loop.Case, async: false

  require Ash.Query

  alias Lagrange.Loop.Rehearsal
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  @blocked %{
    note: %{
      "partial" => true,
      "done" => "nothing",
      "learned" => "nothing",
      "fragile" => "nothing",
      "next" => "nothing",
      "blocked" => "the rehearsal turn cannot write"
    }
  }

  defp checkout!(dir) do
    root = Path.join(dir, "checkout")
    write!(root, "packages/lagrange_loop/lib/a.ex", "defmodule A, do: nil\n")
    write!(root, "openspec/changes/c/tasks.md", "- [ ] 1.1 Do\n")
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    root
  end

  defp cli!(dir) do
    path = Path.join(dir, "fake-claude")
    File.write!(path, "#!/bin/sh\necho '2.1.0 (Claude Code)'\n")
    File.chmod!(path, 0o755)
    path
  end

  defp rehearse(dir, steps) do
    script = ScriptedAgent.start(steps)
    scratch = Path.join(dir, "scratch")

    result =
      Rehearsal.run(checkout!(dir), "c",
        model: "haiku",
        scratch: scratch,
        agent: ScriptedAgent,
        agent_opts: [script: script, executable: cli!(dir)]
      )

    {result, script, scratch}
  end

  defp rows_under(prefix) do
    for resource <- [Loop, TaskRun, Event, Item],
        row <- Ash.read!(resource),
        String.starts_with?(row.repo_root, prefix),
        do: {resource, row}
  end

  @tag scenario: "coding-loop/FR-378/S1"
  test "a converged rehearsal leaves no row in the loop's database", %{dir: dir} do
    {result, script, scratch} = rehearse(dir, [%{write: %{"lib/a.ex" => "defmodule A do end\n"}}])

    assert {:ok, :converged, path} = result
    assert [request] = ScriptedAgent.requests(script)
    assert String.starts_with?(request.cwd, scratch)
    assert File.read!(path) =~ ~r/^  .*: 1 closed \["1\.1"\]/m
    assert rows_under(scratch) == []
  end

  @tag scenario: "coding-loop/FR-378/S2"
  test "a rehearsal that parks on an ask leaves no waiting run behind", %{dir: dir} do
    {result, _script, scratch} = rehearse(dir, [@blocked, @blocked, @blocked])

    assert {:error, text} = result
    assert text =~ "the rehearsal ended waiting"
    assert rows_under(scratch) == []
    assert TaskRun |> Ash.Query.filter(state == :waiting) |> Ash.read!() == []
  end

  @tag scenario: "coding-loop/FR-378/S1"
  test "a rehearsal whose CLI is not signed in returns the failure and leaves no row", %{dir: dir} do
    cli = Path.join(dir, "fake-claude")

    File.write!(cli, """
    #!/bin/sh
    case "$1" in --version) echo "2.1.0 (Claude Code)"; exit 0;; esac
    cat > /dev/null
    echo '{"type":"assistant","error":"authentication_failed","message":{"id":"m1","usage":{"input_tokens":0,"output_tokens":0},"content":[{"type":"text","text":"Not logged in"}]}}'
    echo '{"type":"result","subtype":"success","is_error":true,"result":"Not logged in","session_id":"s1"}'
    exit 1
    """)

    File.chmod!(cli, 0o755)
    scratch = Path.join(dir, "scratch")

    assert {:error, text} =
             Rehearsal.run(checkout!(dir), "c",
               model: "haiku",
               scratch: scratch,
               agent_opts: [executable: cli]
             )

    assert text =~ "the rehearsal ended failed"
    assert rows_under(scratch) == []
  end

  @tag scenario: "coding-loop/FR-378/S1"
  test "a rollback inside the sandbox reaches the caller as the reason, not a match error" do
    error =
      assert_raise Ash.Error.Unknown.UnknownError, ~r/scratch query failed/, fn ->
        Rehearsal.sandbox(fn -> Ash.DataLayer.rollback(Loop, "scratch query failed") end)
      end

    assert error.error == "scratch query failed"
    refute Rehearsal.sandboxed?()
  end

  @tag scenario: "coding-loop/FR-378/S1"
  test "the sandbox still returns the value of a fun that succeeds" do
    assert Rehearsal.sandbox(fn -> :done end) == :done
  end

  @tag scenario: "coding-loop/FR-378/S3"
  test "a scratch repository's run is refused outside the sandbox and kept inside it", %{
    dir: dir
  } do
    marked = Path.join(dir, "marked")
    write!(marked, ".lagrange-rehearsal", "a rehearsal scratch repository\n")

    for root <- ["/tmp/lagrange-rehearsal-7/product", marked] do
      attrs = %{repo_root: root, changes: ["rehearsal"], kind: "code"}

      assert {:error, error} = Ash.create(Loop, attrs, action: :start)
      assert Exception.message(error) =~ "rehearsal's scratch repository"

      assert {:error, _} =
               Ash.create(
                 Event,
                 %{repo_root: root, kind: "started", data: %{}},
                 action: :record
               )

      loop = Rehearsal.sandbox(fn -> Ash.create!(Loop, attrs, action: :start) end)
      assert loop.repo_root == root
      assert rows_under(root) == []
    end

    assert {:ok, _} =
             Ash.create(Loop, %{repo_root: dir, changes: ["c"], kind: "code"}, action: :start)
  end

  @tag scenario: "coding-loop/FR-379/S1"
  test "gc --rehearsals removes the rows of gone scratch repositories only", %{dir: dir} do
    gone = "/tmp/lagrange-rehearsal-#{System.unique_integer([:positive])}/product"
    live = Path.join(dir, "lagrange-rehearsal-5/product")
    File.mkdir_p!(live)

    for root <- [gone, live, dir] do
      loop = Ash.Seed.seed!(Loop, %{repo_root: root, changes: ["rehearsal"], kind: "code"})

      Ash.Seed.seed!(TaskRun, %{
        loop_id: loop.id,
        repo_root: root,
        change: "rehearsal",
        task: "1.1",
        branch: "loop/rehearsal/x",
        state: :waiting,
        ask: "blocked"
      })

      Ash.Seed.seed!(Event, %{loop_id: loop.id, repo_root: root, kind: "parked", data: %{}})

      Ash.Seed.seed!(Item, %{
        repo_root: root,
        kind: "ask",
        addressee: "person",
        reason: "blocked",
        data: %{}
      })
    end

    LagrangeTestKit.Shell.capture()
    File.cd!(dir, fn -> Mix.Tasks.Lagrange.Loop.run(["gc", "--rehearsals", "--dry-run"]) end)
    assert length(rows_under(gone)) == 4

    File.cd!(dir, fn -> Mix.Tasks.Lagrange.Loop.run(["gc", "--rehearsals"]) end)
    assert rows_under(gone) == []
    assert length(rows_under(live)) == 4
    assert length(rows_under(dir)) - length(rows_under(live)) == 4

    lines = printed()
    assert "would remove 1 task_run rows of rehearsals" in lines
    assert "removed 1 loop rows of rehearsals" in lines

    File.cd!(dir, fn -> Mix.Tasks.Lagrange.Loop.run(["gc", "--rehearsals"]) end)
    assert printed() == ["no rehearsal rows to remove"]
  end

  defp printed do
    receive do
      {:mix_shell, :info, [line]} -> [line | printed()]
    after
      0 -> []
    end
  end
end
