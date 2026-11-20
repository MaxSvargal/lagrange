# protects: coding-loop/FR-474 a local rehearsal checks the agent's sign-in and the rehearsal
# database's columns within one second, before any scratch repository or coder turn, and names
# the cause and `--on HOST` when one fails.
defmodule Lagrange.Loop.RehearsePreflightTest do
  # S2 drops a column of `items` inside the test's own sandbox transaction, so the drop rolls back with it.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Rehearsal, Repo}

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

  # The rehearsal of change `c`, its wall time and the coder requests it made.
  defp rehearse(dir, auth) do
    root = checkout!(dir)
    script = ScriptedAgent.start([%{write: %{"lib/a.ex" => "defmodule A do end\n"}}])
    cli = cli!(dir)

    {wall, result} =
      :timer.tc(
        fn ->
          Rehearsal.run(root, "c",
            model: "haiku",
            scratch: Path.join(dir, "scratch"),
            agent: ScriptedAgent,
            agent_opts: [script: script, executable: cli, auth: auth]
          )
        end,
        :millisecond
      )

    {result, wall, ScriptedAgent.requests(script), root}
  end

  @signed_out {:error, "agent CLI not signed in: export CLAUDE_CODE_OAUTH_TOKEN"}

  @tag scenario: "coding-loop/FR-474/S1"
  test "a signed-out CLI stops a local rehearsal before any coder request, naming --on HOST", %{
    dir: dir
  } do
    {result, _wall, requests, root} = rehearse(dir, @signed_out)

    assert {:error, text} = result
    assert text =~ "not signed in"
    assert text =~ "mix lagrange.loop rehearse c --on HOST"
    assert requests == []
    refute File.exists?(Path.join(root, "openspec/changes/c/rehearsal.txt"))
  end

  @tag scenario: "coding-loop/FR-474/S2"
  test "a rehearsal database missing a column of items stops a local rehearsal, naming it", %{
    dir: dir
  } do
    Repo.query!("ALTER TABLE items DROP COLUMN target")

    {result, _wall, requests, _root} = rehearse(dir, :ok)

    assert {:error, text} = result
    assert text =~ "cannot read items"
    assert text =~ "target does not exist"
    refute text =~ "SELECT"
    assert text =~ "mix lagrange.loop rehearse c --on HOST"
    refute text =~ "not signed in"
    assert requests == []
  end

  # The one second of `coding-loop/FR-474` is a time on this host, so it is a
  # benchmark (`testing/FR-1358`); the gate tier proves the order by
  # `requests == []`.
  describe "the preflight's second" do
    @describetag :benchmark

    @tag scenario: "coding-loop/FR-474/S1"
    test "a signed-out CLI stops a local rehearsal within one second", %{dir: dir} do
      {result, wall, _requests, _root} = rehearse(dir, @signed_out)

      assert {:error, _text} = result
      assert wall < 1_000
    end

    @tag scenario: "coding-loop/FR-474/S2"
    test "a database missing a column of items stops a local rehearsal within one second", %{
      dir: dir
    } do
      Repo.query!("ALTER TABLE items DROP COLUMN target")

      {result, wall, _requests, _root} = rehearse(dir, :ok)

      assert {:error, _text} = result
      assert wall < 1_000
    end
  end

  test "a signed-in CLI and a migrated database let the rehearsal run", %{dir: dir} do
    {result, _wall, requests, _root} = rehearse(dir, :ok)

    assert {:ok, :converged, _path} = result
    assert [_] = requests
  end

  test "a CLI whose sign-in cannot be read does not stop the rehearsal", %{dir: dir} do
    {result, _wall, _requests, _root} = rehearse(dir, :unknown)

    assert {:ok, :converged, _path} = result
  end

  describe "Agent.Cli.auth_status/1" do
    defp auth_cli!(dir, body) do
      path = Path.join(dir, "auth-claude")
      File.write!(path, "#!/bin/sh\n" <> body)
      File.chmod!(path, 0o755)
      Lagrange.Loop.Agent.Cli.auth_status(executable: path)
    end

    test "reads loggedIn from auth status --json", %{dir: dir} do
      assert auth_cli!(
               dir,
               ~s([ "$1 $2 $3" = "auth status --json" ] && echo '{"loggedIn": true}'\n)
             ) ==
               :ok

      assert {:error, text} = auth_cli!(dir, ~s(echo '{"loggedIn": false}'; exit 1\n))
      assert text =~ "not signed in"
    end

    test "an answer with no loggedIn is unknown, and stdin is closed", %{dir: dir} do
      assert auth_cli!(dir, "cat > /dev/null; echo 'Unknown command: auth'; exit 2\n") == :unknown
    end
  end
end
