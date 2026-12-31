defmodule Lagrange.Loop.TaskGateGuardsEnvTest do
  @moduledoc "Every commit guard of a task runs in the test build, whatever the runner's env (`testing/FR-9166`)."
  # protects: testing/FR-9166, coding-loop/FR-10026, coding-loop/FR-12491,
  # protects: coding-loop/FR-12492 the guards of a task wait for one seat
  # guards: a stand-in `mix` on a declared PATH records the env each guard ran in.
  use ExUnit.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.TaskGate

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "coding-loop/FR-12492/S1"
  test "one run with MIX_ENV=test judges every guard when the runner env says dev", %{
    tmp_dir: dir
  } do
    log = Path.join(dir, "envs")
    mix = Path.join(dir, "mix")

    File.write!(mix, """
    #!/bin/sh
    printf '%s %s\\n' "$2" "$MIX_ENV" >> '#{log}'
    #{passed()}
    """)

    File.chmod!(mix, 0o755)
    with_env(%{"PATH" => dir <> ":" <> System.get_env("PATH", "")})

    assert %{passed: true, unread: []} = TaskGate.guards(dir, env: [{"MIX_ENV", "dev"}])

    assert File.read!(log) == "readonly,test_integrity,task_ledger test\n"
  end

  test "a MIX_BUILD_ROOT of the runner process does not reach the guards", %{tmp_dir: dir} do
    log = Path.join(dir, "roots")
    mix = Path.join(dir, "mix")

    File.write!(mix, """
    #!/bin/sh
    printf '%s [%s]\\n' "$2" "$MIX_BUILD_ROOT" >> '#{log}'
    #{passed()}
    """)

    File.chmod!(mix, 0o755)

    with_env(%{
      "PATH" => dir <> ":" <> System.get_env("PATH", ""),
      "MIX_BUILD_ROOT" => Path.join(dir, "shared-live")
    })

    assert %{passed: true} = TaskGate.guards(dir, env: [])

    assert File.read!(log) == "readonly,test_integrity,task_ledger []\n"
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
    #{passed()}
    if [ -n "$edited" ]; then
      if [ "$GATEHOUSE_ACTOR" = agent ]; then status=blocked; else status=reported; fi
      printf '{"step":"readonly","status":"%s","findings":[{"file":"openspec/specs/x/spec.md","message":"read-only"}]}\\n' "$status"
    fi
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    with_env(%{"PATH" => bin <> ":" <> System.get_env("PATH", ""), "GATEHOUSE_ACTOR" => "runner"})

    assert %{passed: false, gaming: true, failing: ["readonly"]} = TaskGate.guards(repo, env: [])
  end

  @tag scenario: "coding-loop/FR-12491/S1"
  test "a guard skipped for the step it needs is unread, not gaming", %{tmp_dir: dir} do
    skipped = "skipped: deps_own failed, and this step needs it"

    for {findings, answer} <- [
          {[skipped], %{passed: true, gaming: false, failing: [], unread: ["readonly"]}},
          {[skipped, "read-only"],
           %{passed: false, gaming: true, failing: ["readonly"], unread: []}},
          {["read-only"], %{passed: false, gaming: true, failing: ["readonly"], unread: []}}
        ] do
      rows = Enum.map_join(findings, ",", &~s({"file":null,"message":"#{&1}"}))

      File.write!(Path.join(dir, "mix"), """
      #!/bin/sh
      #{passed()}
      printf '{"step":"readonly","status":"blocked","findings":[#{rows}]}\\n'
      """)

      File.chmod!(Path.join(dir, "mix"), 0o755)
      with_env(%{"PATH" => dir <> ":" <> System.get_env("PATH", "")})

      assert Map.take(TaskGate.guards(dir, env: []), Map.keys(answer)) == answer
    end
  end

  @tag scenario: "coding-loop/FR-12492/S2"
  test "a guard the run never reached is unread, and the ones before it are judged", %{
    tmp_dir: dir
  } do
    File.write!(Path.join(dir, "mix"), """
    #!/bin/sh
    printf '{"step":"readonly","status":"blocked","findings":[{"file":null,"message":"read-only"}]}\\n'
    printf '{"step":"test_integrity","status":"passed","findings":[]}\\n'
    echo '** (Mix) gatehouse.step: no step "task_ledger"' >&2; exit 1
    """)

    File.chmod!(Path.join(dir, "mix"), 0o755)
    with_env(%{"PATH" => dir <> ":" <> System.get_env("PATH", "")})

    assert %{passed: false, gaming: true, failing: ["readonly"], unread: ["task_ledger"]} =
             TaskGate.guards(dir, env: [])
  end

  # A row of each named step, as the real task prints it.
  defp passed do
    ~S"""
    for step in $(echo "$2" | tr , ' '); do printf '{"step":"%s","status":"passed","findings":[]}\n' "$step"; done
    """
  end
end
