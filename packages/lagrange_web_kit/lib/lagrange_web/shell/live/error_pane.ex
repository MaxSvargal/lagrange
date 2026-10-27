defmodule LagrangeWeb.Shell.Live.ErrorPane do
  @moduledoc """
  Browser errors on their way in. Owns `:client_errors`, and draws nothing.

  A `client_error` push carries a message, a stack, a URL and, from a
  preview, a canvas item id. Whose error it is comes from this socket only:
  the scope's tenant, and the variant and run this socket placed under that
  item. A report naming an item this socket did not place is dropped; any
  tenant, variant, run or source in the body is ignored.

  A bucket of 20 reports per 10 s; past it, reports are counted as dropped.
  Reports are buffered by kind and origin and written every 5 s and on
  `terminate/2`; a socket that dies without it loses its buffer, which
  telemetry can afford. Nothing here is shown to the person or can fail their
  page: the `report:` function given to `init/2` takes the scope and one
  entry, and drops and logs what it cannot store.
  """
  import Phoenix.Component, only: [assign: 3]

  @bucket 20
  @bucket_window_ms 10_000
  @flush_ms 5_000

  # One past each byte bound, so an overlong value reaches the resource to be
  # stored truncated and marked, while a page cannot fill this process.
  @keep %{message: 2_049, stack: 16_385, page_url: 2_049}

  @doc "The bucket's size, per `bucket_window_ms/0`."
  @spec bucket() :: pos_integer()
  def bucket, do: @bucket

  @doc "The bucket's window, in milliseconds."
  @spec bucket_window_ms() :: pos_integer()
  def bucket_window_ms, do: @bucket_window_ms

  @doc "Assigns `:client_errors`; `report` writes one entry under the socket's scope."
  @spec init(Phoenix.LiveView.Socket.t(), report: (map(), map() -> term())) ::
          Phoenix.LiveView.Socket.t()
  def init(socket, report: report) when is_function(report, 2) do
    user_agent =
      if Phoenix.LiveView.connected?(socket),
        do: Phoenix.LiveView.get_connect_info(socket, :user_agent)

    assign(socket, :client_errors, %{
      buffer: %{},
      tokens: @bucket,
      window_from: now_ms(),
      armed?: false,
      user_agent: user_agent,
      report: report
    })
  end

  def handle_event("client_error", params, socket) when is_map(params) do
    case origin(socket, params) do
      {:ok, origin} -> {:noreply, admit(socket, report(params, origin))}
      :drop -> {:noreply, socket}
    end
  end

  def handle_event("client_error", _params, socket), do: {:noreply, socket}

  def handle_info(:flush_client_errors, socket) do
    {:noreply, socket |> flush() |> update(&%{&1 | armed?: false})}
  end

  def handle_info(_message, _socket), do: :skip

  @doc """
  Writes every buffered entry and empties the buffer. Called by the timer and
  by the LiveView's `terminate/2`.
  """
  @spec flush(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def flush(
        %{assigns: %{client_errors: %{buffer: buffer, report: report}, scope: scope}} = socket
      )
      when map_size(buffer) > 0 do
    for {_key, entry} <- buffer, do: report.(scope, entry)
    update(socket, &%{&1 | buffer: %{}})
  end

  def flush(socket), do: socket

  # The origin is the socket's, never the report's. No `item_id` is Studio
  # itself; an `item_id` this socket placed is that item's preview; any other
  # is nobody's, and dropped.
  defp origin(socket, %{"item_id" => item_id}) when is_binary(item_id) do
    case Enum.find(socket.assigns[:canvas_items] || [], &(&1.id == item_id)) do
      %{variant_id: variant_id} = item when is_binary(variant_id) ->
        {:ok, %{source: :preview, variant_id: variant_id, run_id: item[:run_id]}}

      _unplaced ->
        :drop
    end
  end

  defp origin(_socket, %{"item_id" => _not_a_string}), do: :drop
  defp origin(_socket, _studio), do: {:ok, %{source: :studio, variant_id: nil, run_id: nil}}

  defp report(params, origin) do
    Map.merge(origin, %{
      message: text(params["message"], @keep.message),
      stack: text(params["stack"], @keep.stack),
      page_url: text(params["url"], @keep.page_url)
    })
  end

  defp text(value, keep) when is_binary(value), do: String.slice(value, 0, keep)
  defp text(_absent, _keep), do: ""

  defp admit(socket, report) do
    socket = refill(socket)
    %{tokens: tokens, user_agent: user_agent} = socket.assigns.client_errors
    key = {report.source, report.variant_id, report.page_url, report.message}
    accepted? = tokens > 0

    socket
    |> update(fn state ->
      entry =
        Map.get(
          state.buffer,
          key,
          Map.merge(report, %{count: 0, dropped: 0, user_agent: user_agent})
        )

      entry =
        if accepted?,
          do: %{entry | count: entry.count + 1},
          else: %{entry | dropped: entry.dropped + 1}

      %{state | buffer: Map.put(state.buffer, key, entry), tokens: max(tokens - 1, 0)}
    end)
    |> arm()
  end

  defp refill(socket) do
    now = now_ms()

    update(socket, fn state ->
      if now - state.window_from >= @bucket_window_ms,
        do: %{state | tokens: @bucket, window_from: now},
        else: state
    end)
  end

  defp arm(%{assigns: %{client_errors: %{armed?: true}}} = socket), do: socket

  defp arm(socket) do
    Process.send_after(self(), :flush_client_errors, @flush_ms)
    update(socket, &%{&1 | armed?: true})
  end

  defp update(socket, fun), do: assign(socket, :client_errors, fun.(socket.assigns.client_errors))

  defp now_ms, do: System.monotonic_time(:millisecond)
end
