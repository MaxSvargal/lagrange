defmodule Lagrange.Loop.DoctorTest do
  # protects: coding-loop/FR-148 the loop reports the machine's readiness
  # before work starts, and refuses a change that needs the signed-out CLI.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.Cli

  defp fixture(dir) do
    loop_dir = Path.join(dir, "srv-loop-claude")
    root = repo!(dir, %{}, config: "[config_dir: #{inspect(loop_dir)}]")
    {root, loop_dir}
  end

  defp doctor(root, auth) do
    LagrangeTestKit.Shell.capture()

    runner = [agent: ScriptedAgent, agent_opts: [auth: auth], env: %{}]

    code =
      try do
        Mix.Tasks.Lagrange.Loop.command(["doctor"], root: root, runner: runner)
        0
      catch
        :exit, {:shutdown, code} -> code
      end

    {code, lines()}
  end

  defp lines do
    Stream.repeatedly(fn ->
      receive do
        {:mix_shell, :info, [line]} -> line
      after
        0 -> nil
      end
    end)
    |> Enum.take_while(& &1)
    |> Map.new(fn line ->
      [name, state] = String.split(line, ": ", parts: 2)
      {name, state}
    end)
  end

  @tag scenario: "coding-loop/FR-148/S1"
  test "a signed-out CLI is reported up front", %{dir: dir} do
    {root, loop_dir} = fixture(dir)

    {code, lines} = doctor(root, {:error, Cli.not_signed_in()})

    assert code != 0
    assert lines["sign-in"] =~ "signed out"
    assert lines["sign-in"] =~ "CLAUDE_CONFIG_DIR=#{loop_dir} claude /login"

    assert Map.delete(lines, "sign-in") == %{
             "base" => "ok",
             "tools" => "ok",
             "copies" => "ok",
             "environment" => "ok",
             "database" => "ok",
             "protocol" => "ok"
           }
  end

  @tag scenario: "coding-loop/FR-148/S2"
  test "unknown sign-in does not block", %{dir: dir} do
    {root, _loop_dir} = fixture(dir)

    {code, lines} = doctor(root, :unknown)

    assert code == 0
    assert lines["sign-in"] == "unknown"
  end

  @tag scenario: "coding-loop/FR-148/S3"
  test "run refuses a change that needs the CLI", %{dir: dir} do
    {root, loop_dir} = fixture(dir)
    tasks = "## 1. Work\n\n- [ ] 1.1 Run `mix test.live` (attended)\n- [ ] 1.2 Code it\n"
    write!(root, "openspec/changes/live/tasks.md", tasks)
    write!(root, "openspec/changes/plain/tasks.md", "## 1. Work\n\n- [ ] 1.1 Code it\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "changes"])
    worktrees = Path.join(Path.dirname(root), "worktrees")

    signed_out = [auth: {:error, Cli.not_signed_in()}]
    pre = [validate: fn _dir, _change -> :ok end]

    {{:refused, reasons}, script} =
      run_loop(root, ["live"], [], preflight: pre, env: %{}, agent_opts: signed_out)

    assert [needs] = Enum.filter(reasons, &(&1 =~ "need the signed-in agent CLI"))
    assert needs =~ "live"
    assert needs =~ "(1.1)"
    assert Enum.any?(reasons, &(&1 =~ "CLAUDE_CONFIG_DIR=#{loop_dir} claude /login"))
    assert ScriptedAgent.requests(script) == []
    refute File.exists?(worktrees) and File.ls!(worktrees) != []

    # coding-loop/FR-471 still refuses every change while signed out; one with
    # no machine task is refused for the sign-in alone.
    {{:refused, plain}, _} =
      run_loop(root, ["plain"], [], preflight: pre, env: %{}, agent_opts: signed_out)

    refute Enum.any?(plain, &(&1 =~ "need the signed-in agent CLI"))
  end
end
