# protects: --follow-main moves the host repository's Lagrange pin to the remote's main with mix deps.update lagrange alone, says so, converges from the moved pin and commits nothing; a failed update puts mix.exs and mix.lock back (deployment/FR-1602)
defmodule LagrangeHost.HostConvergeFollowMainTest do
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

  defp commit(work, text) do
    File.write!(Path.join(work, "README.md"), text)
    git(work, ~w(add README.md))
    git(work, ["commit", "-q", "-m", text])
    git(work, ~w(rev-parse HEAD))
  end

  defp remote(dir) do
    work = Path.join(dir, "work")
    bare = Path.join(dir, "lagrange.git")
    File.mkdir_p!(work)
    git(work, ~w(init -q -b main))
    a = commit(work, "a")
    main = commit(work, "b")
    git(dir, ["clone", "-q", "--bare", work, bare])
    {"file://" <> bare, a, main}
  end

  defp root(dir, url, pin) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    git(dir, ["init", "-q", "-b", "main", root])
    File.write!(Path.join(root, "mix.exs"), ~s|[{:lagrange, git: "#{url}", ref: "#{pin}"}]\n|)

    File.write!(
      Path.join(root, "mix.lock"),
      ~s|%{\n  "lagrange": {:git, "#{url}", "#{pin}", [ref: "#{pin}"]},\n}\n|
    )

    git(root, ~w(add -A))
    git(root, ~w(commit -q -m host))
    root
  end

  # The runner records each command; `deps.update` rewrites the lock as Mix would, or exits `update`.
  defp converge(root, argv, main, update) do
    test = self()

    runner = fn exe, args, opts ->
      send(test, {:ran, exe, args, opts[:cd]})

      case args do
        ["deps.update" | _] when update == 0 ->
          lock = Path.join(root, "mix.lock")
          File.write!(lock, String.replace(File.read!(lock), ~r/"[0-9a-f]{40}"/, ~s|"#{main}"|))
          {"", 0}

        ["deps.update" | _] ->
          File.write!(Path.join(root, "mix.lock"), "broken\n")
          {"", update}

        _ ->
          {"", 0}
      end
    end

    File.cd!(root, fn ->
      capture_io(fn ->
        result =
          try do
            Mix.Tasks.Host.Converge.run(argv,
              runner: runner,
              dirs: [LagrangeHost.package_roles()]
            )
          rescue
            error in Mix.Error -> {:error, error.message}
          end

        send(test, {:result, result})
      end)
    end)
  end

  defp ran do
    receive do
      {:ran, exe, args, cd} -> [{exe, args, cd} | ran()]
    after
      0 -> []
    end
  end

  @tag scenario: "deployment/FR-1602/S1"
  test "the pin follows main", %{tmp_dir: dir} do
    {url, a, main} = remote(dir)
    root = root(dir, url, a)
    head = git(root, ~w(rev-parse HEAD))

    out = converge(root, ["--check", "--follow-main"], main, 0)

    assert_received {:result, :ok}

    assert [
             {"mix", ["deps.update", "lagrange"], ^root},
             {"mix", ["host.converge", "--check"], ^root}
           ] =
             ran()

    assert File.read!(Path.join(root, "mix.exs")) =~ ~s|ref: "#{main}"|
    assert out =~ "follow-main: pin #{a} moved to main #{main} of #{url}", out
    assert out =~ "commit mix.exs and mix.lock", out
    assert git(root, ~w(rev-parse HEAD)) == head
  end

  @tag scenario: "deployment/FR-1602/S2"
  test "a failed update restores the pin", %{tmp_dir: dir} do
    {url, a, main} = remote(dir)
    root = root(dir, url, a)
    exs = File.read!(Path.join(root, "mix.exs"))
    lock = File.read!(Path.join(root, "mix.lock"))

    converge(root, ["--follow-main"], main, 1)

    assert_received {:result, {:error, message}}
    assert message =~ "deps.update", message
    assert [{"mix", ["deps.update", "lagrange"], ^root}] = ran()
    assert File.read!(Path.join(root, "mix.exs")) == exs
    assert File.read!(Path.join(root, "mix.lock")) == lock
  end
end
