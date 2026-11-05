defmodule Lagrange.Engine.Roles.Model.Harness.Wire do
  @moduledoc """
  The one place above `Lagrange.Engine.Harness` that knows what a harness's
  JSON keys mean.

  Every vendor-key read is a named function here, and the platform above reads
  `Event.kind` instead of a string, so a vendor renaming a key is found in one
  place.

  A seam, not a second decoder: the harness port decodes a line and
  translates it to an `Lagrange.Engine.Harness.Event` (`engine/FR-441`).

  The child's version is not read here: only the driver may read the adapter's
  binary version, so the version floor stays behind the port.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Harness
  alias Lagrange.Engine.Harness.Event

  @typedoc "Either a decoded platform event or the harness's own map."
  @type line :: Event.t() | map()

  @doc """
  One harness line, decoded into a platform event.

  `{:error, :unparseable}` for anything that is not a typed JSON object, which
  is `parse_event/1`'s contract and an ordinary occurrence: a harness writes
  log lines to the same stream.
  """
  @spec decode(binary()) :: {:ok, Event.t()} | {:error, :unparseable}
  def decode(line) when is_binary(line) do
    case Harness.decode(line) do
      {:ok, event} -> {:ok, event(event)}
      {:error, :unparseable} -> {:error, :unparseable}
    end
  end

  @doc """
  The platform event for a harness map that is already decoded.
  """
  @spec event(line()) :: Event.t()
  def event(%Event{} = event), do: event

  def event(raw) when is_map(raw), do: Harness.event(raw)

  @doc """
  The harness's own map, whichever form the caller holds.
  """
  @spec raw(line()) :: map()
  def raw(%Event{raw: raw}), do: raw
  def raw(raw) when is_map(raw), do: raw

  @doc """
  What the harness called this line, or `nil` when it named no subtype.
  """
  @spec subtype(line()) :: String.t() | nil
  def subtype(%Event{subtype: subtype}), do: subtype

  def subtype(raw) when is_map(raw) do
    case Map.get(raw, "subtype") do
      subtype when is_binary(subtype) -> subtype
      _absent -> nil
    end
  end

  @doc """
  Whether this is the harness's opening line --- the one carrying the funding
  source, the model identity and the child's version.
  """
  @spec init?(line()) :: boolean()
  def init?(line), do: event(line).kind == :init

  @doc """
  The opening line among a stream, or `nil`.
  """
  @spec init([line()]) :: Event.t() | nil
  def init(lines) when is_list(lines),
    do: Enum.find_value(lines, fn line -> keep(line, :init) end)

  @doc """
  The terminal line among a stream, or `nil`.

  ⚠️ A `result` the harness wrote for a task notification is not the turn's
  terminal line. A session resumed after an interrupt that stopped a
  background task opens with one (`"origin": {"kind": "task-notification"}`,
  no model call, on Claude Code 2.1.280), and the answer to the platform's
  message follows it.
  """
  @spec result([line()]) :: Event.t() | nil
  def result(lines) when is_list(lines),
    do: Enum.find_value(lines, fn line -> keep(line, :result) end)

  @doc """
  The terminal line's own payload, or an empty map.

  ⚠️ For the one caller that dispatches on the terminal line's *open* subtype
  set rather than on a named question. Every closed question about the ending
  --- did it fail, which account paid, what did it cost --- has a named
  function here, and a caller reaching for this one is saying it needs a
  subtype this seam has no opinion about.
  """
  @spec raw_result([line()]) :: map()
  def raw_result(lines) when is_list(lines) do
    case result(lines) do
      nil -> %{}
      %Event{raw: raw} -> raw
    end
  end

  @doc """
  Whether the harness said its own turn failed.

  ⚠️ Both fields, and neither alone: `is_error`, or a `subtype` other than
  `success` (the capped case, where `is_error` is absent). Either is enough.
  """
  @spec failed?([line()]) :: boolean()
  def failed?(lines) when is_list(lines) do
    case result(lines) do
      nil -> false
      %Event{raw: %{"is_error" => true}} -> true
      %Event{subtype: subtype} when is_binary(subtype) -> subtype != "success"
      %Event{} -> false
    end
  end

  @doc """
  The tool calls the harness refused itself, off its terminal line.

  ⚠️ The only place a denied run admits to being one: a run whose every `Write`
  and `Bash` was refused still ends `subtype: "success", is_error: false`, and
  the refusals appear **only** in the terminal line's `permission_denials`.

  `Lagrange.ModelAccess.Cli.Args.permission_mode/1` prevents the cause; this makes
  the symptom legible if that posture is ever lost.

  Empty list for no denials, no terminal line, or a harness that does not report
  the field: absent evidence is not evidence of a denial.
  """
  @spec permission_denials([line()]) :: [map()]
  def permission_denials(lines) when is_list(lines) do
    case result(lines) do
      %Event{raw: %{"permission_denials" => denials}} when is_list(denials) -> denials
      _none -> []
    end
  end

  @doc """
  What the harness said about how the invocation ended, as evidence.

  The classifier's SECOND element. The platform's own cause is decided from the
  driver's outcome and stays authoritative; this sits beside it.
  """
  @spec account([line()]) :: map() | nil
  def account(lines) when is_list(lines) do
    case result(lines) do
      nil -> nil
      %Event{raw: raw} -> elem(Harness.classify_result(raw), 1)
    end
  end

  @doc """
  What the harness offered as the turn's answer, off its terminal line.

  `:absent` distinguishes "no terminal line at all" from "a terminal line with
  no text", which are different failures: the first is a harness cut off, the
  second a harness that finished and said nothing.
  """
  @spec reply_text([line()]) ::
          {:ok, binary()} | :no_terminal_event | :terminal_event_without_text
  def reply_text(lines) when is_list(lines) do
    case result(lines) do
      nil -> :no_terminal_event
      %Event{raw: %{"result" => text}} when is_binary(text) -> {:ok, text}
      %Event{} -> :terminal_event_without_text
    end
  end

  @doc """
  The session the harness says it is running under, or `nil`.

  ⚠️ Read off the `init` line, which is the FIRST thing a harness writes. The
  terminal line carries it too (`Lagrange.ModelAccess.InvocationIdentity`), and
  reading it there would be useless for the one caller that needs it: a
  continuation exists for the endings that never reach a terminal line.
  """
  @spec session_id(line()) :: String.t() | nil
  def session_id(line) do
    case raw(line) do
      %{"session_id" => id} when is_binary(id) and id != "" -> id
      _absent -> nil
    end
  end

  @doc """
  Which model actually ran, named by the harness rather than by config.

  ⚠️ The init line first, the terminal line second, and no platform-side
  setting at all: the harness selects its own model, so a configured value
  would assert the CLI ran something it may not have.
  """
  @spec model_ref(line() | nil, line() | nil) :: String.t() | nil
  def model_ref(init, result), do: named_model(raw_or_empty(init), raw_or_empty(result))

  defp named_model(%{"model" => model}, _result) when is_binary(model), do: model

  defp named_model(_init, %{"modelUsage" => usage}) when is_map(usage) do
    case Map.keys(usage) do
      [model | _rest] when is_binary(model) -> model
      _none -> nil
    end
  end

  defp named_model(_init, _result), do: nil

  defp keep(line, :init) do
    event = event(line)
    if init?(event), do: event
  end

  defp keep(line, :result) do
    event = event(line)
    if Harness.result_line?(raw(event)) and not notification?(raw(event)), do: event
  end

  defp notification?(%{"origin" => %{"kind" => "task-notification"}}), do: true
  defp notification?(_raw), do: false

  defp raw_or_empty(nil), do: %{}
  defp raw_or_empty(line), do: raw(line)
end
