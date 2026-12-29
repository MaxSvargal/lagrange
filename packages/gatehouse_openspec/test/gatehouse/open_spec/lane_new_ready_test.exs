defmodule Gatehouse.OpenSpec.LaneNewReadyTest do
  # protects: coding-loop/FR-832 a new lane whose lock differs from its checkout's is made ready, and --no-ready skips it
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.LaneNew

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mismatch """
  Unchecked dependencies for environment test:
  * ash (Hex package)
    lock mismatch: the dependency is out of date. To fetch locked version run "mix deps.get"
  """

  # A checkout whose working `mix.lock` raised ash past the base's, with a
  # `mix` on the `PATH` that does nothing, for the preparation.
  defp checkout(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), "#!/bin/sh\nexit 0\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)

    main = Path.join(dir, "repo")
    config(main, [])
    put(main, "mix.exs", "")
    put(main, "mix.lock", ~s|%{"ash": {:hex, :ash, "3.37.2"}}\n|)
    git_init(main)
    commit(main, "init")
    put(main, "mix.lock", ~s|%{"ash": {:hex, :ash, "3.38.0"}}\n|)
    File.mkdir_p!(Path.join(main, "deps/ash"))

    {main, [{"PATH", bin <> ":" <> System.get_env("PATH")}]}
  end

  # The readiness seam: each `mix` call goes to the test; `deps.loadpaths`
  # fails with the lock mismatch until a `deps.get` ran in that directory.
  defp mix_stub do
    test = self()

    fn ["mix" | args], dir, _env ->
      send(test, {:mix, args})

      case args do
        ["deps.get"] ->
          File.write!(Path.join(dir, ".fetched"), "")
          {"", 0}

        ["deps.loadpaths" | _] ->
          if File.exists?(Path.join(dir, ".fetched")), do: {"", 0}, else: {@mismatch, 1}
      end
    end
  end

  defp mix_calls do
    receive do
      {:mix, args} -> [args | mix_calls()]
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-832/S4"
  test "coding-loop/FR-832/S4 a new lane whose lock differs from its checkout's is made ready",
       %{tmp_dir: dir} do
    {main, env} = checkout(dir)

    Gatehouse.Config.with_scoped(:ready_cmd, mix_stub(), fn ->
      assert {:ok, path} = LaneNew.create(main, "one", dir: Path.join(dir, "wt/one"), env: env)
      assert File.exists?(Path.join(path, ".fetched"))

      assert mix_calls() == [
               ["deps.loadpaths", "--no-compile"],
               ["deps.get"],
               ["deps.loadpaths", "--no-compile"]
             ]

      assert {:ok, _} =
               LaneNew.create(main, "two",
                 dir: Path.join(dir, "wt/two"),
                 env: env,
                 no_ready: true
               )

      assert mix_calls() == []
    end)
  end

  @tag subject: "coding-loop/FR-2128/lane"
  test "coding-loop/FR-2128 a lane whose mix is lagrange-mix runs no check on dependencies of its lock's cache",
       %{tmp_dir: dir} do
    {main, env} = checkout(dir)
    put(main, "mix.lock", ~s|%{\n  "ash": {:hex, :ash, "3.38.0"},\n}\n|)
    commit(main, "raise ash")
    File.rename!(Path.join(dir, "bin/mix"), Path.join(dir, "bin/lagrange-mix"))
    File.ln_s!("lagrange-mix", Path.join(dir, "bin/mix"))
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_DEPS_CACHE" => Path.join(dir, "cache")})

    Gatehouse.Config.with_scoped(:ready_cmd, mix_stub(), fn ->
      create = &LaneNew.create(main, &1, base: "local", dir: Path.join(dir, "wt/#{&1}"), env: env)
      assert {:ok, _} = create.("one")
      assert mix_calls() == []

      put(main, "mix.lock", ~s|%{"ash": {:hex, :ash, "3.39.0"}}\n|)
      assert {:ok, _} = create.("two")
      assert [["deps.loadpaths", "--no-compile"] | _] = mix_calls()
    end)
  end

  test "a lane whose fetch does not mend its lock is created and named not ready",
       %{tmp_dir: dir} do
    {main, env} = checkout(dir)
    failing = fn ["mix" | _args], _dir, _env -> {"Failed to fetch ash\n", 1} end

    Gatehouse.Config.with_scoped(:ready_cmd, failing, fn ->
      assert {:error, message} =
               LaneNew.create(main, "one", dir: Path.join(dir, "wt/one"), env: env)

      assert message =~ "was created but is not ready"
      assert message =~ "Failed to fetch ash"
      assert File.dir?(Path.join(dir, "wt/one"))
    end)
  end
end
