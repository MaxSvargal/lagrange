# guards: unstated -- an invocation killed before its child opened the channel leaves no writer behind
defmodule Lagrange.ModelAccess.Cli.InputTest do
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.Input
  alias Lagrange.ModelAccess.TestSupport.Eventually

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag subject: "Lagrange.ModelAccess.Cli.Input/owner-killed-before-child-opens"
  test "an owner killed before the child opens the channel leaves no FIFO and no cat", %{
    tmp_dir: dir
  } do
    parent = self()

    owner =
      spawn(fn ->
        {:ok, input} = Input.create(dir)
        send(parent, {:input, Input.open(input)})

        receive do
          :release -> :ok
        end
      end)

    assert_receive {:input, %Input{writer: writer, path: path}}, 5_000
    os_pid = cat_os_pid(writer)
    monitor = Process.monitor(writer)

    Process.exit(owner, :kill)

    assert_receive {:DOWN, ^monitor, :process, ^writer, _reason}, 5_000
    refute File.exists?(path)
    assert eventually(fn -> not alive?(os_pid) end)
  end

  defp cat_os_pid(writer) do
    assert eventually(fn -> is_integer(reported_os_pid(writer)) end)
    reported_os_pid(writer)
  end

  # A port answers `os_pid: 0` until its forker has reported the child.
  defp reported_os_pid(writer) do
    {:links, links} = Process.info(writer, :links)

    with port when is_port(port) <- Enum.find(links, &is_port/1),
         {:os_pid, os_pid} when os_pid > 0 <- Port.info(port, :os_pid) do
      os_pid
    else
      _unreported -> nil
    end
  end

  defp alive?(os_pid),
    do: match?({_out, 0}, System.cmd("kill", ["-0", "#{os_pid}"], stderr_to_stdout: true))

  defp eventually(check), do: Eventually.holds?(check, timeout: 20_000, interval: 20)
end
