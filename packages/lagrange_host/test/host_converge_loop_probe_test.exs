# protects: a converged loop host ends with the loop probe's rows printed and a signed-out agent CLI leaves the converge at exit 0, while a converge that stopped runs no probe and a check run touches no account (deployment/FR-251, design D8, task 4.3)
defmodule LagrangeHost.HostConvergeLoopProbeTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)

  defp root(dir) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    config = LagrangeHost.load(root)

    derived =
      LagrangeHost.Playbook.derive(config, root, [], [LagrangeHost.package_roles()])

    LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), derived)
    root
  end

  # A remote that answers every account with a signed-out agent CLI and nothing else wrong.
  defp remote(test) do
    fn "ssh", [_target, command], _opts ->
      send(test, {:remote, command})

      rows =
        for acct <- ["dev1", "dev2"], into: "" do
          "ok #{acct}:uv 0.10.9\nfail #{acct}:agent-cli:#{acct} the agent CLI account #{acct} is signed out\n"
        end

      {rows, 0}
    end
  end

  defp converge(root, argv, status) do
    test = self()

    File.cd!(root, fn ->
      out =
        capture_io(fn ->
          result =
            try do
              Mix.Tasks.Host.Converge.run(argv,
                tools: fn _, _ -> :ok end,
                runner: fn _exe, _args, _opts -> {"", status} end,
                remote_runner: remote(test),
                dirs: [LagrangeHost.package_roles()]
              )

              :ok
            rescue
              e in Mix.Error -> {:error, e.message}
            end

          send(test, {:result, result})
        end)

      receive do
        {:result, result} -> {out, result}
      end
    end)
  end

  test "a signed-out agent CLI prints a fail row and the converge still exits 0", %{tmp_dir: dir} do
    {out, result} = converge(root(dir), [], 0)

    assert result == :ok, out
    assert out =~ ~r/^ok converge converged/m
    assert out =~ ~r/^fail dev1:agent-cli:dev1 /m, out
    assert out =~ "next: sudo -u dev1 -i claude /login", out
    assert_received {:remote, _}
  end

  test "a converge that failed runs no probe and still fails", %{tmp_dir: dir} do
    {_out, result} = converge(root(dir), [], 2)

    assert {:error, _} = result
    refute_received {:remote, _}
  end

  test "a check run reads no account", %{tmp_dir: dir} do
    {_out, result} = converge(root(dir), ["--check"], 0)

    assert result == :ok
    refute_received {:remote, _}
  end
end
