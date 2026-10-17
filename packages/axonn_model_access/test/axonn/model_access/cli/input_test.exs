# guards: unstated -- an invocation killed before its child opened the channel leaves no writer behind
defmodule Axonn.ModelAccess.Cli.InputTest do
  use ExUnit.Case, async: true

  alias Axonn.ModelAccess.Cli.Input

  @moduletag :tmp_dir

  test "an owner killed before the child opens the channel leaves no FIFO and no cat", %{
    tmp_dir: dir
  } do
    parent = self()

    owner =
      spawn(fn ->
        {:ok, input} = Input.create(dir)
        send(parent, {:input, Input.open(input)})
        Process.sleep(:infinity)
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

  defp eventually(check, deadline \\ System.monotonic_time(:millisecond) + 20_000) do
    cond do
      check.() -> true
      System.monotonic_time(:millisecond) > deadline -> false
      true -> Process.sleep(20) && eventually(check, deadline)
    end
  end
end
