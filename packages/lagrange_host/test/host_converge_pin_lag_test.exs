# protects: every converge, check or real, names how far the Lagrange pin lags the remote's main and how many of those commits touch the roles and gate scripts, and never stops on it (deployment/FR-1601)
defmodule LagrangeHost.HostConvergePinLagTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)

  defp git(dir, args) do
    {out, 0} =
      System.cmd("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@example.com" | args],
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  defp commit(work, path, text) do
    file = Path.join(work, path)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, text)
    git(work, ["add", path])
    git(work, ["commit", "-q", "-m", text])
    git(work, ~w(rev-parse HEAD))
  end

  # A bare remote whose main is three commits past `a`, the second touching the roles.
  defp remote(dir) do
    work = Path.join(dir, "work")
    bare = Path.join(dir, "lagrange.git")
    File.mkdir_p!(work)
    git(work, ~w(init -q -b main))
    a = commit(work, "README.md", "a")
    commit(work, "docs/one.md", "b")

    commit(
      work,
      "packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate",
      "c"
    )

    main = commit(work, "docs/two.md", "d")
    git(dir, ["clone", "-q", "--bare", work, bare])
    {"file://" <> bare, work, a, main}
  end

  defp root(dir, url, pin) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    config = LagrangeHost.load(root)
    derived = LagrangeHost.Playbook.derive(config, root, [], [LagrangeHost.package_roles()])
    LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), derived)

    File.write!(
      Path.join(root, "mix.lock"),
      ~s|%{\n  "lagrange": {:git, "#{url}", "#{pin}", [ref: "#{pin}"]},\n}\n|
    )

    root
  end

  defp converge(root, checkout, argv) do
    test = self()

    File.cd!(root, fn ->
      capture_io(fn ->
        Mix.Tasks.Host.Converge.run(argv,
          runner: fn _exe, _args, _opts ->
            send(test, :converged)
            {"", 0}
          end,
          remote_runner: fn "ssh", _args, _opts -> {"", 0} end,
          dirs: [LagrangeHost.package_roles()],
          lagrange_checkout: checkout
        )
      end)
    end)
  end

  @tag scenario: "deployment/FR-1601/S1"
  test "a lagging pin is named and the converge goes on", %{tmp_dir: dir} do
    {url, work, a, main} = remote(dir)
    root = root(dir, url, a)

    out = converge(root, work, ["--check"])

    assert out =~
             ~r/^warn PIN-LAG pin #{a}, main #{main} of #{Regex.escape(url)}: 3 commits behind, 1 touch packages\/lagrange_host\/priv\/ansible/m,
           out

    assert out =~ ~r/^ok converge checked$/m, out
    assert_received :converged
    refute File.exists?(Path.join(root, "deps"))
  end

  @tag scenario: "deployment/FR-1601/S1"
  test "the commits behind are counted where git refuses implicit bare repositories", %{
    tmp_dir: dir
  } do
    {url, work, a, _main} = remote(dir)
    root = root(dir, url, a)

    env = [
      {"GIT_CONFIG_COUNT", "1"},
      {"GIT_CONFIG_KEY_0", "safe.bareRepository"},
      {"GIT_CONFIG_VALUE_0", "explicit"}
    ]

    System.put_env(env)
    on_exit(fn -> Enum.each(env, fn {key, _} -> System.delete_env(key) end) end)

    assert converge(root, work, ["--check"]) =~ "3 commits behind, 1 touch"
  end

  @tag scenario: "deployment/FR-1601/S2"
  test "a pin at main is ok", %{tmp_dir: dir} do
    {url, work, _a, main} = remote(dir)
    root = root(dir, url, main)

    out = converge(root, work, [])

    assert out =~ ~r/^ok PIN-LAG pin #{main} is main of #{Regex.escape(url)}$/m, out
    assert out =~ ~r/^ok converge converged$/m, out
  end

  @tag scenario: "deployment/FR-1601/S3"
  test "an unreadable remote never blocks a converge", %{tmp_dir: dir} do
    {_url, work, a, _main} = remote(dir)
    root = root(dir, "file://" <> Path.join(dir, "missing.git"), a)

    out = converge(root, work, [])

    assert out =~ ~r/^warn PIN-LAG pin #{a}: the main of file:\/\/.*missing\.git is unknown: /m,
           out

    assert out =~ ~r/^ok converge converged$/m, out
    assert_received :converged
  end
end
