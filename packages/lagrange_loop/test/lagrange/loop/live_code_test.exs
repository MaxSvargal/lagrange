# protects: coding-loop/FR-1948 a running loop keeps the code it started with when its checkout is rebuilt under it
defmodule Lagrange.Loop.LiveCodeTest do
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.LiveCode
  alias Mix.Tasks.Lagrange.Loop, as: LoopTask

  @moduletag tmp_dir: true

  # Compiles `source` and returns its beams, unloaded again: they exist only as binaries.
  defp beams(source) do
    for {module, binary} <- Code.compile_string(source) do
      unload(module)
      {module, binary}
    end
  end

  defp unload(module) do
    :code.purge(module)
    :code.delete(module)
    :code.purge(module)
  end

  defp write(ebin, beams) do
    for {module, binary} <- beams, do: File.write!(Path.join(ebin, "#{module}.beam"), binary)
  end

  @tag scenario: "coding-loop/FR-1948/S1"
  test "the checkout is rebuilt under a live run", %{tmp_dir: dir} do
    n = System.unique_integer([:positive])
    step = Module.concat([LiveCodeFixture, "Step#{n}"])
    added = Module.concat([LiveCodeFixture, "Added#{n}"])

    rebuilt =
      beams("""
      defmodule #{inspect(added)} do
        def run, do: :rebuilt
      end

      defmodule #{inspect(step)} do
        def run, do: #{inspect(added)}.run()
      end
      """)

    started = beams("defmodule #{inspect(step)}, do: (def run, do: :started)")

    ebin = Path.join(dir, "_build/dev/lib/demo/ebin")
    File.mkdir_p!(ebin)
    write(ebin, started)

    # The run's VM lists the build's directories once, at start, as a release or a cached path does.
    assert :code.add_path(String.to_charlist(ebin), :cache) in [true, :ok]

    on_exit(fn ->
      :code.del_path(String.to_charlist(ebin))
      Enum.each([step, added], &unload/1)
    end)

    assert LiveCode.preload(Path.join(dir, "_build"), lanes: step) == 1

    # The checkout moves and is compiled: the step now calls a module the run never listed.
    write(ebin, rebuilt)

    assert step.run() == :started
    refute :code.is_loaded(added)
  end

  for {name, args} <- [
        {"the MCP server", ["mcp"]},
        {"a delivery", ["deliver", "00000000"]}
      ] do
    @tag scenario: "coding-loop/FR-1948/S1"
    test "#{name} loads what its configuration calls, before the beam goes", %{dir: root} do
      lazy = lazy_beams!()
      File.write!(Path.join(root, ".gatehouse.exs"), "[tests: [lanes: #{inspect(lazy.named)}]]")
      {:ok, log} = :logger.get_handler_config(:default)

      on_exit(fn ->
        _ = :logger.remove_handler(:default)
        :logger.add_handler(:default, log.module, Map.drop(log, [:id, :module]))
      end)

      capture_io("", fn ->
        try do
          LoopTask.command(unquote(args), root: root)
        rescue
          Mix.Error -> :ok
        end
      end)

      File.rm_rf!(lazy.ebin)
      assert lazy.named.run() == :started
    end
  end

  @tag scenario: "coding-loop/FR-1948/S2"
  test "a module of the build that no run calls stays on disk" do
    lazy = lazy_beams!()
    unload(Lagrange.Loop.PrepareSigns)

    LiveCode.preload(Mix.Project.build_path(), [])

    assert Enum.reject(Application.spec(:lagrange_loop, :modules), &:code.is_loaded/1) == []
    refute :code.is_loaded(lazy.named)
    refute :code.is_loaded(lazy.called)
  end

  # An application of the build that the loop does not depend on: `named` calls `called`.
  defp lazy_beams! do
    n = System.unique_integer([:positive])
    lib = Path.join(Mix.Project.build_path(), "lib/live_code_fixture_#{n}")
    ebin = Path.join(lib, "ebin")
    called = Module.concat([LiveCodeFixture, "Called#{n}"])
    named = Module.concat([LiveCodeFixture, "Named#{n}"])
    File.mkdir_p!(ebin)

    write(
      ebin,
      beams("""
      defmodule #{inspect(called)}, do: (def run, do: :started)
      defmodule #{inspect(named)}, do: (def run, do: #{inspect(called)}.run())
      """)
    )

    :code.add_path(String.to_charlist(ebin))

    on_exit(fn ->
      :code.del_path(String.to_charlist(ebin))
      Enum.each([named, called], &unload/1)
      File.rm_rf!(lib)
    end)

    refute :code.is_loaded(named)
    %{named: named, called: called, ebin: ebin}
  end

  test "a module outside the directory is not loaded", %{tmp_dir: dir} do
    n = System.unique_integer([:positive])
    other = Module.concat([LiveCodeFixture, "Other#{n}"])
    ebin = Path.join(dir, "elsewhere/ebin")
    File.mkdir_p!(ebin)
    write(ebin, beams("defmodule #{inspect(other)}, do: (def run, do: :other)"))
    :code.add_path(String.to_charlist(ebin))
    on_exit(fn -> :code.del_path(String.to_charlist(ebin)) end)

    LiveCode.preload(Path.join(dir, "_build"), lanes: other)
    refute :code.is_loaded(other)
  end
end
