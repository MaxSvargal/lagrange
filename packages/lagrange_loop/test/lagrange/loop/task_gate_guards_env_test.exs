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
end
