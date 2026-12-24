# protects: a converge reruns a play a transient host fault stopped, at most twice, and never reruns a task failure (deployment/FR-9343)
defmodule LagrangeHost.HostConvergeRetryTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)

  defp root(dir) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    config = LagrangeHost.load(root)
    derived = LagrangeHost.Playbook.derive(config, root, [], [LagrangeHost.package_roles()])
    LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), derived)
    root
  end

  # A fake play runner that answers each run with the next `{output, status}` of `runs`,
  # writes the output into the collectable the task hands it, and tells the test the env.
  defp converge(root, runs) do
    test = self()
    {:ok, queue} = Agent.start_link(fn -> runs end)

    out =
      File.cd!(root, fn ->
        capture_io(fn ->
          try do
            Mix.Tasks.Host.Converge.run([],
              runner: fn _exe, _args, opts ->
                {text, status} = Agent.get_and_update(queue, fn [run | rest] -> {run, rest} end)
                send(test, {:play, opts[:env]})
                {Enum.into([text], opts[:into]), status}
              end,
              remote_runner: fn "ssh", _args, _opts -> {"", 0} end,
              dirs: [LagrangeHost.package_roles()]
            )
          rescue
            error in Mix.Error -> IO.puts("RAISED " <> error.message)
          end
        end)
      end)

    {out, plays()}
  end

  defp plays(n \\ 0) do
    receive do
      {:play, _env} -> plays(n + 1)
    after
      0 -> n
    end
  end

  @unreachable "fatal: [h]: UNREACHABLE! => {\"msg\": \"Data could not be sent to remote host\"}\n"

  @tag scenario: "deployment/FR-9343/S1"
  test "two unreachable runs then a clean one converge", %{tmp_dir: dir} do
    {out, plays} = converge(root(dir), [{@unreachable, 4}, {@unreachable, 4}, {"ok\n", 0}])

    assert plays == 3
    assert [_, _] = Regex.scan(~r/^warn retry run \d of 3: ansible-playbook exited 4: /m, out)
    assert out =~ ~r/^warn retry run 1 of 3: ansible-playbook exited 4: a host unreachable/m
    assert out =~ ~r/^ok converge converged$/m, out
    refute out =~ "RAISED"
  end

  @tag scenario: "deployment/FR-9343/S1"
  test "a connection reset mid-play is named and retried", %{tmp_dir: dir} do
    reset =
      "fatal: [h]: FAILED! => {\"msg\": \"kex_exchange_identification: read: Connection reset by peer\"}\n"

    sudo =
      "fatal: [h]: FAILED! => {\"msg\": \"Timeout (12s) waiting for privilege escalation prompt: \"}\n"

    {out, plays} = converge(root(dir), [{reset, 2}, {sudo, 2}, {"ok\n", 0}])

    assert plays == 3
    assert out =~ ~r/^warn retry run 1 of 3: ansible-playbook exited 2: connection reset/m, out

    assert out =~
             ~r/^warn retry run 2 of 3: ansible-playbook exited 2: privilege escalation timeout/m,
           out

    assert out =~ ~r/^ok converge converged$/m, out
  end

  @tag scenario: "deployment/FR-9343/S2"
  test "a task failure fails at once", %{tmp_dir: dir} do
    failed = "fatal: [h]: FAILED! => {\"msg\": \"the unit failed to start\"}\n"

    {out, plays} = converge(root(dir), [{failed, 2}, {"ok\n", 0}])

    assert plays == 1
    refute out =~ ~r/^warn retry/m
    assert out =~ ~r/^fail converge ansible-playbook exited 2$/m, out
    assert out =~ "RAISED host.converge:"
  end

  @tag scenario: "deployment/FR-9343/S3"
  test "three unreachable runs fail with the fault named", %{tmp_dir: dir} do
    {out, plays} = converge(root(dir), List.duplicate({@unreachable, 4}, 4))

    assert plays == 3
    assert [_, _] = Regex.scan(~r/^warn retry /m, out)

    assert out =~
             ~r/^fail converge ansible-playbook exited 4 on 3 runs: a host unreachable$/m,
           out

    assert out =~ "RAISED host.converge:"
  end

  test "the play runs with ssh retries, a connect timeout and pipelining unless the caller sets them",
       %{
         tmp_dir: dir
       } do
    root = root(dir)
    config = LagrangeHost.load(root)

    {_exe, _args, opts} = LagrangeHost.converge(config, root, vars: %{})
    assert {"ANSIBLE_SSH_RETRIES", "3"} in opts[:env]
    assert {"ANSIBLE_TIMEOUT", "30"} in opts[:env]
    assert {"ANSIBLE_PIPELINING", "1"} in opts[:env]

    {_exe, _args, opts} =
      LagrangeHost.converge(config, root,
        vars: %{"ANSIBLE_TIMEOUT" => "90", "ANSIBLE_PIPELINING" => "0"}
      )

    refute Enum.any?(opts[:env], &match?({"ANSIBLE_TIMEOUT", _}, &1))
    refute Enum.any?(opts[:env], &match?({"ANSIBLE_PIPELINING", _}, &1))
  end
end
