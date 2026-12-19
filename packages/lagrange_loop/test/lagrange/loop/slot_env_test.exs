defmodule Lagrange.Loop.SlotEnvTest do
  @moduledoc "A command the runner spawns in a slot never inherits the loop runtime's build env (`coding-loop/FR-10330`)."
  # protects: coding-loop/FR-10330
  # guards: the unset table of env/1 and a source scan; the scan is the only way to see a new call site.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Spawn, as: SlotEnv

  test "env/1 unsets the runtime variables the caller does not name" do
    env = SlotEnv.env([{"MIX_DEPS_PATH", "/slot/deps"}, {"MIX_ENV", "test"}])

    assert {"MIX_DEPS_PATH", "/slot/deps"} in env
    refute {"MIX_DEPS_PATH", nil} in env

    for name <- ~w(MIX_BUILD_ROOT MIX_BUILD_PATH MIX_LOCKFILE LAGRANGE_PATH),
        do: assert({name, nil} in env)
  end

  test "cmd/3 runs with the runtime variables unset" do
    System.put_env("MIX_BUILD_ROOT", "/runtime/build")
    on_exit(fn -> System.delete_env("MIX_BUILD_ROOT") end)

    assert {"[]\n", 0} =
             SlotEnv.cmd("sh", ["-c", ~s(echo "[$MIX_BUILD_ROOT]")],
               cd: "/tmp",
               deadline: 10_000
             )
  end

  @own_runtime ~w(runtime.ex code_follow.ex slot.ex inbox.ex invariants.ex)

  test "every System.cmd with a cd: in lib goes through SlotEnv" do
    lib = Path.expand("../../../lib", __DIR__)

    offenders =
      for file <- Path.wildcard(Path.join(lib, "**/*.ex")),
          Path.basename(file) not in @own_runtime,
          Path.basename(file) != "lagrange.loop.ex",
          {line, n} <- file |> File.read!() |> String.split("\n") |> Enum.with_index(1),
          line =~ "System.cmd(",
          call =
            file |> File.read!() |> String.split("\n") |> Enum.slice(n - 1, 8) |> Enum.join("\n"),
          call =~ ~r/\bcd:/,
          do: "#{Path.relative_to(file, lib)}:#{n}"

    assert offenders == []
  end
end
