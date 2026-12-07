defmodule Lagrange.ModelAccess.Cli.Fifo do
  @moduledoc """
  The FIFO behind `Lagrange.ModelAccess.Cli.Input`: made `0600` in a
  directory, written by a `cat` port, and released when the launch shell
  never opened it.
  """
  @moduledoc tier: :internal

  require Logger

  @writer_script ~S([ -p "$1" ] && exec cat >"$1")
  @release_script ~S(exec 3<>"$1"; rm -f "$1")

  @doc "Makes a FIFO in `dir`, readable and writable by its owner only."
  @spec make(String.t()) :: {:ok, String.t()} | {:error, {:launch_refused, String.t()}}
  def make(dir) when is_binary(dir) do
    path = Path.join(dir, ".input-#{System.unique_integer([:positive])}")

    case System.cmd("mkfifo", ["-m", "600", path], stderr_to_stdout: true) do
      {_out, 0} -> {:ok, path}
      {out, status} -> {:error, {:launch_refused, "mkfifo exited #{status}: #{String.trim(out)}"}}
    end
  rescue
    error in ErlangError -> {:error, {:launch_refused, Exception.message(error)}}
  end

  @doc "Starts the writer of the FIFO at `path`, linked to the calling process."
  @spec open(String.t()) :: pid()
  def open(path) do
    owner = self()
    spawn_link(fn -> writer(path, owner) end)
  end

  @doc "Removes the FIFO if the launch shell never opened it."
  @spec release(String.t()) :: :ok
  def release(path) do
    if File.exists?(path) do
      _ = System.cmd("/bin/sh", ["-c", @release_script, "sh", path], stderr_to_stdout: true)
      _ = File.rm(path)
    end

    :ok
  rescue
    error ->
      Logger.warning("model-access: could not release input #{path}: #{Exception.message(error)}")
      :ok
  end

  defp writer(path, owner) do
    Process.flag(:trap_exit, true)

    # ⚠️ `:exit_status` keeps the port alive as long as `cat`, whose stdout is the FIFO.
    port =
      Port.open({:spawn_executable, "/bin/sh"}, [
        :binary,
        :exit_status,
        args: ["-c", @writer_script, "sh", path]
      ])

    loop(port, owner, path)
  end

  defp loop(port, owner, path) do
    receive do
      {:write, data} ->
        loop(command(port, data), owner, path)

      :close ->
        close_port(port)

      {:EXIT, ^owner, _reason} ->
        close_port(port)
        release(path)

      {:EXIT, ^port, _reason} ->
        loop(nil, owner, path)

      {^port, {:exit_status, _status}} ->
        loop(nil, owner, path)

      _other ->
        loop(port, owner, path)
    end
  end

  defp command(nil, _data), do: nil

  defp command(port, data) do
    Port.command(port, data)
    port
  rescue
    ArgumentError -> nil
  end

  defp close_port(nil), do: :ok

  defp close_port(port) do
    Port.close(port)
    :ok
  rescue
    ArgumentError -> :ok
  end
end
