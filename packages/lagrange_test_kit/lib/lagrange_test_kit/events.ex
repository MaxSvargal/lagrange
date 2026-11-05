defmodule LagrangeTestKit.Events do
  @moduledoc """
  Waits on the telemetry event that causes a change (`testing/FR-047`):
  `listen/1` attaches a handler for the calling test and detaches it when the
  test exits. The handler forwards an event emitted by the test, a process
  it started, or a process no test owns, so async tests do not see each
  other's events; `assert_event/3` and `refute_event/3` take
  one bounded receive over it, matching the event's metadata.

      listen([:my_app, :job, :done])
      act()
      assert_event([:my_app, :job, :done], %{id: ^id})
  """
  @moduledoc tier: :public

  @default_timeout quote(do: ExUnit.configuration()[:assert_receive_timeout])

  @doc """
  Attaches a handler for `event` to the calling test, once per event, and
  returns its reference. Call it before the action that emits the event.
  """
  @spec listen([atom()] | [[atom()]]) :: reference() | [reference()]
  def listen([first | _rest] = events) when is_list(first), do: Enum.map(events, &listen/1)

  def listen(event) when is_list(event) do
    case Process.get({__MODULE__, event}) do
      nil ->
        ref = make_ref()
        :ok = :telemetry.attach(ref, event, &__MODULE__.forward/4, {self(), ref})
        Process.put({__MODULE__, event}, ref)
        ExUnit.Callbacks.on_exit({__MODULE__, ref}, fn -> :telemetry.detach(ref) end)
        ref

      ref ->
        ref
    end
  end

  @doc false
  def forward(event, measurements, metadata, {dest, ref}) do
    if dest in LagrangeTestKit.Owner.chain() or unowned?(),
      do: send(dest, {event, ref, measurements, metadata})
  end

  defp unowned?,
    do: Process.get(:"$callers", []) == [] and is_nil(LagrangeTestKit.Owner.lookup())

  @doc """
  Asserts `event` arrives within `timeout` ms (ExUnit's
  `assert_receive_timeout` by default) with metadata matching `pattern`,
  and returns `{measurements, metadata}`. Attaches first when `listen/1`
  was not called, so only events after this call are seen.
  """
  defmacro assert_event(event, pattern \\ quote(do: _), timeout \\ @default_timeout) do
    quote do
      event = unquote(event)
      ref = LagrangeTestKit.Events.listen(event)

      {_event, _ref, measurements, metadata} =
        ExUnit.Assertions.assert_receive(
          {^event, ^ref, _measurements, unquote(pattern)},
          unquote(timeout)
        )

      {measurements, metadata}
    end
  end

  @doc "Refutes that `event` arrives within `timeout` ms with metadata matching `pattern`."
  defmacro refute_event(event, pattern \\ quote(do: _), timeout \\ @default_timeout) do
    quote do
      event = unquote(event)
      ref = LagrangeTestKit.Events.listen(event)

      ExUnit.Assertions.refute_receive(
        {^event, ^ref, _measurements, unquote(pattern)},
        unquote(timeout)
      )
    end
  end
end
