defmodule Lagrange.Engine.Roles.Model.Delegated.RawStream do
  @moduledoc """
  The optional record of what the harness actually wrote, line by line, before
  anything decoded it (`agents`: *"Keeping the raw undecoded stream is a
  decision, bounded and swept"*).

  `Lagrange.ModelAccess.Cli` frames the child's bytes into lines
  and redacts them against the credentials it gave that child. This module is
  what those lines are appended to when -- and only when -- someone turned the
  record on for the run. It holds the buffer and nothing else: the decision, the
  path and the redaction are all the driver's, because all three are things this
  module must not be able to disagree with it about.

  The file is written through the engine `:workspace` port
  (`Lagrange.Engine.Workspace`, `sandbox/FR-1558`): the sink is a small
  process that buffers lines and appends them every 64 KB
  and at close, so a run path on a remote home costs one round trip per
  flush, not per line.

  ## ⚠️ What is in the file

  The whole conversation verbatim: the prompt, every tool's arguments and every
  tool's results, as they crossed the wire. It is the same data as the run
  itself, concentrated into one artifact -- which is why it is off by default,
  chosen per run, written only inside the path the platform derives from the
  run's own identity, and swept after seven days. The one thing it does not
  hold is a credential the invocation supplied, because the driver redacts each
  line before handing it here.

  ## ⚠️ It can only cost the record, never the run

  Nothing that describes an invocation may end one. So every
  failure here -- a file that cannot be created, a disk that filled halfway
  through -- answers by **disabling the sink for the rest of the invocation** and
  logging once. There is no error to propagate and no second attempt: a sink that
  retried a full disk per line would turn one failure into thousands of log
  lines while the agent it is describing waits.

  `nil` is the disabled sink, and it is what `open/2` answers for a run that
  never asked for one. Every function here takes it, so the driver's byte path
  has one shape rather than a branch per call.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Binding
  alias Lagrange.Engine.Workspace

  # The per-run file of runs kept before `agents/FR-264`; only the sweep reads it.
  # ⚠️ NDJSON, one envelope per line in arrival order: a JSON array would need
  # a closing bracket, and the invocations worth debugging end by being killed.
  @legacy_filename "raw-stream.ndjson"

  # `agents/FR-264`: one file per invocation, under the stage's directory.
  @streams "streams"

  # The stage directory a caller that named no stage writes under.
  @unattributed "unattributed"

  @flush_bytes 64 * 1024

  @typedoc "An open sink, or `nil` for a run that keeps no raw record."
  @type t :: pid() | nil

  @typedoc "The invocation a record is of: its stage and its call."
  @type invocation :: %{
          optional(:stage_id) => String.t() | nil,
          optional(:call) => String.t() | atom()
        }

  @doc """
  The file one invocation's raw record is written to, under its run's storage
  path (`agents/FR-264`):
  `<storage_path>/streams/<stage_id>/<call>-<n>.ndjson`, where `n` is the
  next free index for that call in the stage's directory, from 1.
  """
  @spec path(binary(), invocation() | nil) :: binary()
  def path(storage_path, record) when is_binary(storage_path) do
    record = record || %{}
    dir = Path.join([storage_path, @streams, segment(record[:stage_id], @unattributed)])
    call = segment(record[:call], "invocation")
    Path.join(dir, "#{call}-#{next_index(dir, call)}.ndjson")
  end

  @doc "The directory every invocation record of a run sits under."
  @spec streams_dir(binary()) :: binary()
  def streams_dir(storage_path) when is_binary(storage_path),
    do: Path.join(storage_path, @streams)

  @doc "The single file a run kept before records were divided by invocation."
  @spec legacy_path(binary()) :: binary()
  def legacy_path(storage_path) when is_binary(storage_path),
    do: Path.join(storage_path, @legacy_filename)

  # ⚠️ A path segment is a stage id or a call name, never free text: anything
  # else is replaced, so no value can climb out of the run's directory.
  defp segment(nil, default), do: default

  defp segment(value, default) do
    case value |> to_string() |> String.replace(~r/[^A-Za-z0-9_-]/, "") do
      "" -> default
      clean -> clean
    end
  end

  defp next_index(dir, call) do
    case Workspace.ls(dir) do
      {:ok, names} ->
        names
        |> Enum.flat_map(fn name ->
          case Regex.run(~r/\A#{Regex.escape(call)}-(\d+)\.ndjson\z/, name) do
            [_, n] -> [String.to_integer(n)]
            nil -> []
          end
        end)
        |> Enum.max(fn -> 0 end)
        |> Kernel.+(1)

      {:error, _} ->
        1
    end
  end

  @doc """
  Opens the sink for one invocation of the run at `storage_path`, or answers
  `nil`.

  `nil` whenever the run did not ask for a record, when there is no storage path
  to write into, or when the file cannot be created -- the three are one answer
  because the invocation proceeds identically in all three.
  """
  @spec open(binary() | nil, boolean(), invocation() | nil) :: t()
  def open(storage_path, capture?, record \\ nil)

  def open(_storage_path, false, _record), do: nil
  def open(nil, _capture?, _record), do: nil

  def open(storage_path, true, record) when is_binary(storage_path) do
    file = path(storage_path, record)

    # ⚠️ The file is this invocation's own, and one that exists already is
    # someone else's.
    with :ok <- Workspace.mkdir_p(Path.dirname(file)),
         false <- Workspace.exists?(file) && {:error, :eexist},
         :ok <- Workspace.write(file, "", []) do
      impl = Binding.impl(:workspace)

      {:ok, sink} =
        Agent.start_link(fn ->
          Binding.bind(:workspace, impl)
          %{file: file, buffer: [], size: 0}
        end)

      sink
    else
      {:error, reason} ->
        Logger.warning(
          "agents: raw capture is on but #{file} could not be opened " <>
            "(#{:file.format_error(reason)}); this invocation keeps no raw record"
        )

        nil
    end
  end

  @doc """
  Appends one already-redacted line, answering the sink to use next.

  The answer is the same sink when the write succeeded and `nil` when it did
  not, so a caller that keeps the answer stops writing after the first failure
  and one that ignores it is still safe. ⚠️ A failure does **not** close the
  sink: the caller that opened it closes it, once, however the invocation
  ends, and a close here would be a second one on the same sink.

  ⚠️ `line` is written as it was framed, with the newline this adds back. It is
  the caller's job to have redacted it, and the caller's for a reason: the
  credentials belong to the invocation, and a line redacted here would be
  redacted against whatever this module could guess.
  """
  @spec write(t(), iodata()) :: t()
  def write(nil, _line), do: nil

  def write(sink, line) do
    case Agent.get_and_update(sink, &buffer(&1, [line, ?\n])) do
      :ok -> sink
      {:error, reason} -> disable(sink, reason)
    end
  catch
    :exit, reason -> disable(sink, reason)
  end

  defp buffer(state, bytes) do
    state = %{state | buffer: [state.buffer, bytes], size: state.size + IO.iodata_length(bytes)}

    if state.size >= @flush_bytes, do: flush(state), else: {:ok, state}
  end

  defp flush(%{size: 0} = state), do: {:ok, state}

  defp flush(state) do
    answer =
      try do
        Workspace.append(state.file, state.buffer)
      rescue
        error -> {:error, error}
      end

    {answer, %{state | buffer: [], size: 0}}
  end

  defp disable(_sink, reason) do
    Logger.warning(
      "agents: raw capture could not be written (#{inspect(reason)}); " <>
        "disabling it for the rest of this invocation"
    )

    nil
  end

  @doc """
  Closes the sink, answering `:ok` however it goes.

  ⚠️ The last lines are still buffered when the invocation ends, so this is
  where they reach the file -- and where a failure to flush them surfaces. It
  is logged and swallowed for the same reason as every other failure here: the
  invocation is over, and the run's outcome is not this file's to change.
  """
  @spec close(t()) :: :ok
  def close(nil), do: :ok

  def close(sink) do
    case Agent.get_and_update(sink, &flush/1) do
      :ok ->
        :ok

      {:error, reason} ->
        Logger.warning("agents: raw capture could not be flushed (#{inspect(reason)})")
    end

    Agent.stop(sink)
  catch
    :exit, _gone -> :ok
  end
end
