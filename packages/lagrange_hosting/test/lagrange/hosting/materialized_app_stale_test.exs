defmodule Lagrange.Hosting.MaterializedAppStaleTest do
  @moduledoc """
  `ensure_started/1` restarts a running preview whose dependencies or
  configuration changed after it booted: Phoenix's code reloader refuses to
  compile past a changed `mix.lock`, `mix.exs` or `config/`.
  """

  # guards: unstated -- a running preview restarts when its dependencies or configuration change

  use ExUnit.Case, async: true

  alias Lagrange.Hosting.MaterializedApp

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "config"))

    for file <- ["mix.exs", "mix.lock", "config/dev.exs"],
        do: File.write!(Path.join(dir, file), "")

    port =
      Port.open({:spawn_executable, "/bin/sh"}, [
        :binary,
        args: ["-c", "sleep 30; :", "mix phx.server"]
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", "#{pid}"], stderr_to_stdout: true) end)

    {_, 0} = System.cmd("sh", ["-c", "cd #{dir} && " <> MaterializedApp.boot_mark()])
    :ok
  end

  @tag subject: "Lagrange.Hosting.MaterializedApp/server-booted-after-last-dependency-change-left"
  test "a server that booted after the last dependency change is left running", %{tmp_dir: dir} do
    assert answer(dir) == :leave
  end

  for file <- ["mix.lock", "mix.exs", "config/dev.exs"] do
    @tag subject: "Lagrange.Hosting.MaterializedApp/server-booted-before-changed-restarted"
    test "a server that booted before #{file} changed is restarted", %{tmp_dir: dir} do
      later = :os.system_time(:second) + 5
      File.touch!(Path.join(dir, unquote(file)), later)

      assert answer(dir) == :restart
    end
  end

  @tag subject: "Lagrange.Hosting.MaterializedApp/server-boot-mark-left-running"
  test "a server with no boot mark is left running", %{tmp_dir: dir} do
    File.rm_rf!(Path.join(dir, "_build"))
    File.touch!(Path.join(dir, "mix.lock"), :os.system_time(:second) + 5)

    assert answer(dir) == :leave
  end

  defp answer(dir) do
    {output, 0} = System.cmd("sh", ["-c", MaterializedApp.probe_script(:root, dir)])
    MaterializedApp.probe_answer(output)
  end
end
