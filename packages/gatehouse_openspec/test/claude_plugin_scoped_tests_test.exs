defmodule Gatehouse.OpenSpec.ClaudePluginScopedTestsTest do
  @moduledoc """
  The post-edit test hook runs an edited test with the deps and build
  paths its checkout was prepared with, which `session-start.sh` records
  in the checkout's stamp (`verification/FR-1051`). The checkout is
  prepared by the real `SessionStart` hook over a `mix` stub that logs
  each command with the two paths it saw.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1051

  @scripts Path.expand("../priv/claude_plugin/scripts", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/usr/bin/env bash
    printf '%s deps=%s build=%s\\n' "$1" "${MIX_DEPS_PATH-unset}" "${MIX_BUILD_PATH-unset}" >> "#{dir}/mix.log"
    exit 0
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)

    checkout = Path.join(dir, "lane")
    File.mkdir_p!(Path.join(checkout, "test"))
    File.write!(Path.join(checkout, ".gatehouse.exs"), "[]\n")
    File.write!(Path.join(checkout, "mix.exs"), "")
    File.write!(Path.join(checkout, "mix.lock"), "%{}\n")

    {:ok,
     bin: bin,
     checkout: checkout,
     shared: Path.join(dir, "shared"),
     edited: Path.join(checkout, "test/a_test.exs"),
     log: Path.join(dir, "mix.log")}
  end

  defp run(ctx, script, input, env) do
    input_file = Path.join(ctx.tmp_dir, "input.json")
    File.write!(input_file, JSON.encode!(input))

    System.cmd("bash", ["-c", ~s("$0" < "$1"), Path.join(@scripts, script), input_file],
      env:
        [
          {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
          {"CLAUDE_PROJECT_DIR", nil},
          {"MIX_ENV", nil},
          {"MIX_DEPS_PATH", nil},
          {"MIX_BUILD_PATH", nil}
        ] ++ env,
      stderr_to_stdout: true
    )
  end

  defp prepare(ctx, env \\ []) do
    assert {_, 0} = run(ctx, "session-start.sh", %{cwd: ctx.checkout}, env)
  end

  defp edit(ctx, env \\ []) do
    assert {_, 0} = run(ctx, "scoped-tests.sh", %{tool_input: %{file_path: ctx.edited}}, env)
    ctx.log |> File.read!() |> String.split("\n", trim: true) |> List.last()
  end

  defp stamp(ctx), do: File.read!(Path.join(ctx.checkout, "_build/gatehouse_prepared"))

  @tag scenario: "verification/FR-1051/S1"
  test "verification/FR-1051/S1 a recorded deps path", ctx do
    deps = Path.join(ctx.shared, "deps")
    prepare(ctx, [{"MIX_DEPS_PATH", deps}])

    assert edit(ctx) == "test deps=#{deps} build=unset"
  end

  @tag scenario: "verification/FR-1051/S2"
  test "verification/FR-1051/S2 no stamp", ctx do
    assert edit(ctx, [{"MIX_DEPS_PATH", "/tmp/d"}]) == "test deps=/tmp/d build=unset"
  end

  test "the stamp keeps the lock's hash and env first, then each path set, made absolute",
       ctx do
    prepare(ctx, [{"MIX_DEPS_PATH", "../shared/deps"}, {"MIX_BUILD_PATH", "/b/_build"}])

    assert [_hash_and_env, deps, build] = String.split(stamp(ctx), "\n", trim: true)
    assert deps == "MIX_DEPS_PATH=#{Path.join(ctx.checkout, "../shared/deps")}"
    assert build == "MIX_BUILD_PATH=/b/_build"

    assert edit(ctx, [{"MIX_BUILD_PATH", "/other/_build"}]) ==
             "test deps=#{Path.join(ctx.checkout, "../shared/deps")} build=/b/_build"
  end

  test "a checkout prepared with no deps path runs without another checkout's", ctx do
    prepare(ctx)

    assert [_hash_and_env] = String.split(stamp(ctx), "\n", trim: true)
    assert edit(ctx, [{"MIX_DEPS_PATH", "/elsewhere/deps"}]) == "test deps=unset build=unset"
  end

  test "a changed deps path prepares the checkout again", ctx do
    File.mkdir_p!(Path.join(ctx.checkout, "deps"))
    prepare(ctx, [{"MIX_DEPS_PATH", "/one/deps"}])
    prepare(ctx, [{"MIX_DEPS_PATH", "/one/deps"}])
    prepare(ctx, [{"MIX_DEPS_PATH", "/two/deps"}])

    steps = ctx.log |> File.read!() |> String.split("\n", trim: true)
    assert Enum.count(steps, &String.starts_with?(&1, "deps.get ")) == 2
    assert stamp(ctx) =~ "MIX_DEPS_PATH=/two/deps\n"
  end
end
