# protects: deployment/FR-264, the loop checkout's setup is due again when the converge moved the checkout onto another
# commit under the same lock file and profile (a new migration would otherwise stay unapplied), and a failed setup,
# which writes no stamp, is due again; a setup that succeeded stamps the checkout's deps with the lock they were
# fetched for, as the watch reads it (coding-loop/FR-741)
defmodule LagrangeHost.LoopSetupOnMoveTest do
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @repo_yml Path.join(LagrangeHost.package_roles(), "loop_host/tasks/repo.yml")

  defp script(tasks, name_part) do
    task = Enum.find(tasks, &String.contains?(&1["name"] || "", name_part))
    argv = task["ansible.builtin.command"]["argv"]
    # the argv is [..., "sh", "-c", SCRIPT, "sh", args...]; the script is the item after "-c"
    {script, args} =
      argv |> Enum.drop_while(&(&1 != "-c")) |> tl() |> then(fn [s, "sh" | a] -> {s, a} end)

    {script, args}
  end

  defp sh(script, args, env_dir) do
    {out, _} =
      System.cmd("sh", ["-c", script, "sh" | args],
        cd: env_dir,
        env: [{"PATH", env_dir <> "/bin:" <> System.get_env("PATH")}]
      )

    String.split(out, "\n", trim: true)
  end

  defp git(dir, args) do
    {_, 0} =
      System.cmd("git", ["-C", dir | args],
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ]
      )
  end

  test "a move to another commit under the same lock and profile differs from the stamp; a failed setup leaves no stamp",
       %{tmp_dir: dir} do
    tasks = YamlElixir.read_from_file!(@repo_yml)
    {state, _} = script(tasks, "What the setup last ran against")
    {stamp_script, _} = script(tasks, "The stamp records what the setup ran against")

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "sha256sum"), "#!/bin/sh\nshasum -a 256\n")
    File.chmod!(Path.join(bin, "sha256sum"), 0o755)

    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    git(repo, ["init", "-b", "main", "-q"])
    File.write!(Path.join(repo, "mix.lock"), "lock\n")
    git(repo, ["add", "."])
    git(repo, ["commit", "-q", "-m", "one"])
    profile = Path.join(dir, "profile")
    File.write!(profile, "profile\n")
    stamp = Path.join(dir, "stamp")
    args = [Path.join(repo, "mix.lock"), profile, stamp, repo]

    # no stamp: the setup is due
    assert [now] = sh(state, args, dir)
    assert now =~ ~r/ [0-9a-f]{40}$/

    # a setup that succeeded writes the stamp, and the state then matches it
    sh(stamp_script, args, dir)
    assert [^now, ^now] = sh(state, args, dir)

    # the deps are stamped with the sha256 of the lock they were fetched for
    fetched = :crypto.hash(:sha256, "lock\n") |> Base.encode16(case: :lower)
    assert File.read!(Path.join(repo, "deps/.lagrange-lock")) == fetched <> "\n"

    # the checkout moves onto a commit that adds a migration but keeps the lock file
    File.write!(Path.join(repo, "migration.exs"), "m\n")
    git(repo, ["add", "."])
    git(repo, ["commit", "-q", "-m", "two"])
    assert [moved, ^now] = sh(state, args, dir)
    assert moved != now
  end

  test "the due condition compares the current line with the stamp line" do
    tasks = YamlElixir.read_from_file!(@repo_yml)
    due = Enum.find(tasks, &String.contains?(&1["name"] || "", "Whether the setup is due"))
    cond = due["ansible.builtin.set_fact"]["lagrange_repo_setup_due"]
    assert cond =~ "stdout_lines[0]"
    assert cond =~ "stdout_lines[1]"
  end
end
