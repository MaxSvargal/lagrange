# protects: `mix host.converge --host NAME --lagrange REF` converges one host from a clone at REF's commit (deployment/FR-475)
defmodule LagrangeHost.HostConvergeLagrangeRefTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)

  defp git(dir, args) do
    {out, 0} =
      System.cmd(
        "git",
        ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@example.com" | args],
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  defp commit(dir, text) do
    File.write!(Path.join(dir, "README.md"), text)
    git(dir, ~w(add README.md))
    git(dir, ["commit", "-q", "-m", text])
    git(dir, ~w(rev-parse HEAD))
  end

  defp converge(root, argv, lagrange) do
    test = self()

    File.cd!(root, fn ->
      try do
        Mix.Tasks.Host.Converge.run(argv,
          tools: fn _, _ -> :ok end,
          runner: fn exe, args, opts ->
            send(test, {:ran, exe, args, opts})
            {"", 0}
          end,
          lagrange_checkout: lagrange
        )

        :ok
      rescue
        e in Mix.Error -> {:error, e.message}
      end
    end)
  end

  @tag scenario: "deployment/FR-475/S1"
  test "a branch the checkout holds", %{tmp_dir: dir} do
    lagrange = Path.join(dir, "lagrange")
    File.mkdir_p!(lagrange)
    git(lagrange, ~w(init -q -b main))
    commit(lagrange, "one\n")
    git(lagrange, ~w(checkout -q -b fix))
    fix = commit(lagrange, "two\n")
    git(lagrange, ~w(checkout -q main))

    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)

    assert :ok = converge(root, ["--host", "dev", "--lagrange", "fix", "--check"], lagrange)

    assert_received {:ran, "mix", ["host.converge", "--host", "dev", "--check"], opts}
    env = Map.new(opts[:env])
    assert env["LAGRANGE_SOURCE_REF"] == "fix"
    assert Path.dirname(env["LAGRANGE_PATH"]) == Path.join(root, "_build/lagrange")
    assert git(env["LAGRANGE_PATH"], ~w(rev-parse HEAD)) == fix
    assert opts[:cd] == root
    refute_received {:ran, _, _, _}
  end

  @tag scenario: "deployment/FR-475/S2"
  test "no host named", %{tmp_dir: dir} do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)

    assert {:error, message} = converge(root, ["--lagrange", "fix"], Path.join(dir, "none"))
    assert message =~ "--host"
    refute_received {:ran, _, _, _}
  end
end
