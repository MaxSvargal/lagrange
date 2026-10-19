if Mix.env() == :test do
  defmodule Axonn.TestKit.Events do
    @moduledoc """
    Waits on the telemetry event that causes a change (`testing/FR-047`):
    `listen/1` attaches a `:telemetry_test` handler for the calling test and
    detaches it when the test exits; `assert_event/3` and `refute_event/3` take
    one bounded receive over it, matching the event's metadata.

        listen([:my_app, :job, :done])
        act()
        assert_event([:my_app, :job, :done], %{id: ^id})
    """

    @default_timeout 100

    @doc """
    Attaches a handler for `event` to the calling test, once per event, and
    returns its reference. Call it before the action that emits the event.
    """
    @spec listen([atom()] | [[atom()]]) :: reference() | [reference()]
    def listen([first | _rest] = events) when is_list(first), do: Enum.map(events, &listen/1)

    def listen(event) when is_list(event) do
      case Process.get({__MODULE__, event}) do
        nil ->
          ref = :telemetry_test.attach_event_handlers(self(), [event])
          Process.put({__MODULE__, event}, ref)
          ExUnit.Callbacks.on_exit({__MODULE__, ref}, fn -> :telemetry.detach(ref) end)
          ref

        ref ->
          ref
      end
    end

    @doc """
    Asserts `event` arrives within `timeout` ms with metadata matching
    `pattern`, and returns `{measurements, metadata}`. Attaches first when
    `listen/1` was not called, so only events after this call are seen.
    """
    defmacro assert_event(event, pattern \\ quote(do: _), timeout \\ @default_timeout) do
      quote do
        event = unquote(event)
        ref = Axonn.TestKit.Events.listen(event)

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
        ref = Axonn.TestKit.Events.listen(event)

        ExUnit.Assertions.refute_receive(
          {^event, ^ref, _measurements, unquote(pattern)},
          unquote(timeout)
        )
      end
    end
  end
end
