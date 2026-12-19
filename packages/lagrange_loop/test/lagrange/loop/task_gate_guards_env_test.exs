defmodule Lagrange.Loop.TaskGateGuardsEnvTest do
  @moduledoc "Every commit guard of a task runs in the test build, whatever the runner's env (`testing/FR-9166`)."
  # protects: testing/FR-9166, coding-loop/FR-10026
  # guards: a stand-in `mix` on a declared PATH records the env each guard ran in.
  use ExUnit.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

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
    with_env(%{"PATH" => dir <> ":" <> System.get_env("PATH", "")})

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

    with_env(%{
      "PATH" => dir <> ":" <> System.get_env("PATH", ""),
      "MIX_BUILD_ROOT" => Path.join(dir, "shared-live")
    })

    assert %{passed: true} = TaskGate.guards(dir, env: [])

    assert File.read!(log) |> String.split("\n", trim: true) ==
             ["readonly []", "test_integrity []", "task_ledger []"]
  end
end
