defmodule Lagrange.ModelAccess.Cli.Input do
  @moduledoc """
  The live input channel of one CLI child: a FIFO under the run's storage
  path, opened by the launch shell as the child's stdin, and written by a
  `cat` port this module owns. muontrap owns the launch port's own stdin, so
  this is a second channel.

  `create/1` makes the FIFO (`0600`), `Lagrange.ModelAccess.Cli.Launch` opens it
  as stdin and unlinks it, `open/1` starts the writer, `line/2` writes one
  JSON message, `close/1` is the child's EOF, and `discard/1` cleans up on
  every exit path.

  The writer is its own process so a busy `Port.command/2` never blocks the
  driver's deadlines. It traps exits, so a `cat` dying of `EPIPE` does not
  reach the driver. If the launch shell never opened the FIFO, `discard/1`
  opens it read-write and unlinks it while holding it: a `cat` whose shell
  opens before the unlink is freed, and one arriving after finds no FIFO.
  """
  @moduledoc tier: :internal

  require Logger

  @enforce_keys [:path]
  defstruct [:path, :writer]

  @type t :: %__MODULE__{path: String.t(), writer: pid() | nil}

  @writer_script ~S([ -p "$1" ] && exec cat >"$1")
  @release_script ~S(exec 3<>"$1"; rm -f "$1")

  @doc "Creates the FIFO under `storage_path`, readable and writable by its owner only."
  @spec create(String.t()) :: {:ok, t()} | {:error, {:launch_refused, String.t()}}
  def create(storage_path) when is_binary(storage_path) do
    path = Path.join(storage_path, ".input-#{System.unique_integer([:positive])}")

    case System.cmd("mkfifo", ["-m", "600", path], stderr_to_stdout: true) do
      {_out, 0} -> {:ok, %__MODULE__{path: path}}
      {out, status} -> {:error, {:launch_refused, "mkfifo exited #{status}: #{String.trim(out)}"}}
    end
  rescue
    error in ErlangError -> {:error, {:launch_refused, Exception.message(error)}}
  end

  @doc "Starts the writer, linked to the calling process."
  @spec open(t()) :: t()
  def open(%__MODULE__{path: path} = input) do
    owner = self()
    %{input | writer: spawn_link(fn -> writer(path, owner) end)}
  end

  @doc "Writes `message` as one JSON line."
  @spec line(t(), map()) :: :ok
  def line(%__MODULE__{writer: writer}, message) when is_pid(writer) and is_map(message) do
    send(writer, {:write, [Jason.encode_to_iodata!(message), ?\n]})
    :ok
  end

  def line(%__MODULE__{}, _message), do: :ok

  @doc "Writes `text` as it is."
  @spec text(t(), binary()) :: :ok
  def text(%__MODULE__{writer: writer}, text) when is_pid(writer) and is_binary(text) do
    send(writer, {:write, text})
    :ok
  end

  def text(%__MODULE__{}, _text), do: :ok

  @doc "Closes the channel: the child reads EOF once everything written has reached it."
  @spec close(t()) :: t()
  def close(%__MODULE__{writer: writer} = input) when is_pid(writer) do
    send(writer, :close)
    %{input | writer: nil}
  end

  def close(%__MODULE__{} = input), do: input

  @doc """
  Ends the writer whatever it is doing, and removes the FIFO if the launch
  shell never opened it. Safe to call more than once.
  """
  @spec discard(t() | nil) :: :ok
  def discard(nil), do: :ok

  def discard(%__MODULE__{writer: writer, path: path}) do
    if is_pid(writer) do
      Process.unlink(writer)
      Process.exit(writer, :kill)
    end

    release(path)
  end

  defp release(path) do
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
