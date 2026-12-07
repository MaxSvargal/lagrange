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

  alias Lagrange.ModelAccess.Cli.Fifo

  @enforce_keys [:path]
  defstruct [:path, :writer]

  @type t :: %__MODULE__{path: String.t() | nil, writer: pid() | nil}

  @doc "The channel of a child started at a remote home: written through `relay`, with no FIFO here."
  @spec remote(pid()) :: t()
  def remote(relay) when is_pid(relay), do: %__MODULE__{path: nil, writer: relay}

  @doc "Creates the FIFO in `dir`, readable and writable by its owner only."
  @spec create(String.t()) :: {:ok, t()} | {:error, {:launch_refused, String.t()}}
  def create(dir) when is_binary(dir) do
    with {:ok, path} <- Fifo.make(dir), do: {:ok, %__MODULE__{path: path}}
  end

  @doc "Starts the writer, linked to the calling process."
  @spec open(t()) :: t()
  def open(%__MODULE__{path: path} = input), do: %{input | writer: Fifo.open(path)}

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

    if path, do: Fifo.release(path)
    :ok
  end
end
