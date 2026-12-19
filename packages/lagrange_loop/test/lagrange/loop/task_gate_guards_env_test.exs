defmodule Lagrange.Loop.TaskGateGuardsEnvTest do
  @moduledoc "Every commit guard of a task runs in the test build, whatever the runner's env (`testing/FR-9166`)."
  # protects: testing/FR-9166, coding-loop/FR-10026
  # guards: a stand-in `mix` on PATH records the env each guard ran in; PATH is global, so not async.
  use ExUnit.Case, async: false

  alias Lagrange.Loop.TaskGate

  @moduletag :tmp_dir

  test "the guards run with MIX_ENV=test when the runner env says dev", %{tmp_dir: dir} do
    log = Path.join(dir, "envs")
    mix = Path.join(dir, "mix")

    File.write!(mix, """
    #!/bin/sh
    printf '%s %s\\n' "$2" "$MIX_ENV" >> '#{log}'
    printf '{"step":"%s","status":"passed","findings":[]}\\n' "$2"
    """)

    File.chmod!(mix, 0o755)
    path = System.get_env("PATH")
    System.put_env("PATH", dir <> ":" <> path)
    on_exit(fn -> System.put_env("PATH", path) end)

    assert %{passed: true, unread: []} = TaskGate.guards(dir, env: [{"MIX_ENV", "dev"}])

    assert File.read!(log) |> String.split("\n", trim: true) ==
             ["readonly test", "test_integrity test", "task_ledger test"]
  end

  test "a MIX_BUILD_ROOT of the runner process does not reach the guards", %{tmp_dir: dir} do
    log = Path.join(dir, "roots")
    mix = Path.join(dir, "mix")

    File.write!(mix, """
    #!/bin/sh
    printf '%s [%s]\\n' "$2" "$MIX_BUILD_ROOT" >> '#{log}'
    printf '{"step":"%s","status":"passed","findings":[]}\\n' "$2"
    """)

    File.chmod!(mix, 0o755)
    path = System.get_env("PATH")
    root = System.get_env("MIX_BUILD_ROOT")
    System.put_env("PATH", dir <> ":" <> path)
    System.put_env("MIX_BUILD_ROOT", Path.join(dir, "shared-live"))

    on_exit(fn ->
      System.put_env("PATH", path)

      if root,
        do: System.put_env("MIX_BUILD_ROOT", root),
        else: System.delete_env("MIX_BUILD_ROOT")
    end)

    assert %{passed: true} = TaskGate.guards(dir, env: [])

    assert File.read!(log) |> String.split("\n", trim: true) ==
             ["readonly []", "test_integrity []", "task_ledger []"]
  end

  # The stand-in `mix` judges as gatehouse's readonly step does: a changed path under
  # `openspec/specs/` blocks for actor `agent` and is only reported for any other actor.
  @tag scenario: "coding-loop/FR-10390/S6"
  test "a read-only edit in a real repo blocks under a runner whose actor is runner", %{
    tmp_dir: dir
  } do
    repo = Path.join(dir, "repo")
    spec = Path.join(repo, "openspec/specs/x/spec.md")
    File.mkdir_p!(Path.dirname(spec))
    File.write!(spec, "approved\n")
    git = fn args -> {_, 0} = System.cmd("git", args, cd: repo, stderr_to_stdout: true) end
    git.(["init", "-q", "-b", "main"])
    git.(["add", "."])
    git.(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "init"])
    File.write!(spec, "edited by a coder\n")

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    edited=$(git status --porcelain -- openspec/specs)
    if [ "$2" = readonly ] && [ -n "$edited" ]; then
      if [ "$GATEHOUSE_ACTOR" = agent ]; then status=blocked; else status=reported; fi
      printf '{"step":"readonly","status":"%s","findings":[{"file":"openspec/specs/x/spec.md","message":"read-only"}]}\\n' "$status"
    else
      printf '{"step":"%s","status":"passed","findings":[]}\\n' "$2"
    fi
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    path = System.get_env("PATH")
    actor = System.get_env("GATEHOUSE_ACTOR")
    System.put_env(%{"PATH" => bin <> ":" <> path, "GATEHOUSE_ACTOR" => "runner"})

    on_exit(fn ->
      System.put_env("PATH", path)

      if actor,
        do: System.put_env("GATEHOUSE_ACTOR", actor),
        else: System.delete_env("GATEHOUSE_ACTOR")
    end)

    assert %{passed: false, gaming: true, failing: ["readonly"]} = TaskGate.guards(repo, env: [])
  end
end
