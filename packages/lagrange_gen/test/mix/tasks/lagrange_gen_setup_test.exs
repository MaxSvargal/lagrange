defmodule Mix.Tasks.LagrangeGen.SetupTest do
  use ExUnit.Case, async: true

  alias Mix.Tasks.Lagrange.Setup

  @deps [:lagrange_kernel, :ecto_sql, :lagrange_loop, :gatehouse, :gatehouse_openspec]

  defmodule Shell do
    def info(line), do: send(self(), {:info, line})
    def error(line), do: send(self(), {:error, line})
  end

  defp recorder(fun) do
    parent = self()

    fn args, env ->
      send(parent, {:ran, args})
      fun.(args, env)
    end
  end

  describe "a prepared checkout" do
    @describetag scenario: "platform/FR-336/S1"

    test "a second run reports every step ok and exits 0" do
      opts = [
        cmd: recorder(fn _args, _env -> {"", 0} end),
        find: &"/usr/bin/#{&1}",
        deps: @deps,
        preflight: fn -> {:ok, "environment: ok"} end,
        shell: Shell
      ]

      for _run <- 1..2 do
        assert Setup.run([], opts) == List.duplicate(:ok, 7)
      end

      assert_received {:ran, ["lagrange.db.preflight"]}
      assert_received {:ran, ~w(lagrange.loop setup)}
      assert_received {:ran, ["gatehouse.openspec.harnesses"]}
    end
  end

  describe "a machine without Docker" do
    @describetag scenario: "platform/FR-336/S2"

    test "names Docker on the compose and loop steps, runs the rest, and exits non-zero" do
      cmd =
        recorder(fn
          ["lagrange.db.preflight"], _env -> {"nothing is listening on localhost:5432", 1}
          ["lagrange.loop", "setup"], _env -> {"`docker` is not on PATH", 1}
          _args, _env -> {"", 0}
        end)

      opts = [
        cmd: cmd,
        find: fn _exe -> nil end,
        deps: @deps,
        preflight: fn -> {:ok, "environment: ok"} end,
        shell: Shell
      ]

      assert catch_exit(Setup.run([], opts)) == {:shutdown, 1}

      assert_received {:error, "services: failed" <> services}
      assert services =~ "install Docker"
      assert_received {:error, "loop: failed" <> loop}
      assert loop =~ "install Docker"
      assert loop =~ "LAGRANGE_LOOP_DATABASE_URL"

      for step <- ["schemas", "hooks", "harnesses"] do
        line = step <> ": ok"
        assert_received {:info, ^line}
      end

      assert_received {:ran, ["gatehouse.githooks"]}
    end
  end
end
