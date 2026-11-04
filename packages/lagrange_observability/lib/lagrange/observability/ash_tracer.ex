defmodule Lagrange.Observability.AshTracer do
  @moduledoc """
  Emits `[:lagrange, :action, domain, resource, action]` spans for every Ash
  action (`observability/FR-001`). Always on, beside
  `OpentelemetryAsh`.
  """
  @moduledoc tier: :public
  use Ash.Tracer

  alias Lagrange.Resource.Span

  @frames {__MODULE__, :frames}

  @impl true
  def trace_type?(type), do: type == :action

  @impl true
  def start_span(_type, _name) do
    Span.open_action()
    push(%{started: System.monotonic_time(), prefix: nil, meta: %{}, error: nil})
    :ok
  end

  @impl true
  def set_metadata(_type, %{domain: domain, resource: resource, action: action} = metadata) do
    update(fn frame ->
      domain = Ash.Domain.Info.short_name(domain)
      resource = Ash.Resource.Info.short_name(resource)
      action = action_name(action)

      meta =
        Span.metadata(%{
          action: "#{domain}.#{resource}.#{action}",
          tenant_id: tenant_id(metadata[:tenant]),
          actor_kind: Span.actor_kind(metadata[:actor])
        })

      prefix = [:lagrange, :action, domain, resource, action]
      Span.emit(prefix ++ [:start], %{system_time: System.system_time()}, meta)
      %{frame | prefix: prefix, meta: meta}
    end)

    :ok
  end

  def set_metadata(_type, _metadata), do: :ok

  @impl true
  def set_error(error, _opts), do: set_error(error)

  @impl true
  def set_error(error) do
    update(&%{&1 | error: error})
    :ok
  end

  @impl true
  def set_handled_error(error, _opts), do: set_error(error)

  @impl true
  def stop_span do
    reported = Span.close_action()

    case pop() do
      %{prefix: prefix} = frame when is_list(prefix) ->
        meta =
          frame.meta
          |> Map.put_new_lazy(:tenant_id, fn -> reported end)
          |> Map.merge(outcome(frame.error))
          |> Map.reject(fn {_key, value} -> is_nil(value) end)

        Span.emit(prefix ++ [:stop], %{duration: System.monotonic_time() - frame.started}, meta)

      _frame ->
        :ok
    end

    :ok
  end

  @impl true
  def get_span_context, do: nil

  @impl true
  def set_span_context(_context), do: :ok

  defp outcome(nil), do: %{outcome: :ok}

  defp outcome(error),
    do: Map.merge(%{outcome: :error}, Span.metadata(%{error_kind: error_kind(error)}))

  defp error_kind(%{__struct__: module}), do: module
  defp error_kind(_error), do: nil

  defp action_name(%{name: name}), do: name
  defp action_name(name) when is_atom(name), do: name

  defp tenant_id(tenant) when is_binary(tenant), do: tenant
  defp tenant_id(%{tenant_id: id}) when is_binary(id), do: id
  defp tenant_id(%{id: id}) when is_binary(id), do: id
  defp tenant_id(_tenant), do: nil

  defp push(frame), do: Process.put(@frames, [frame | Process.get(@frames, [])])

  defp pop do
    case Process.get(@frames, []) do
      [frame | rest] ->
        Process.put(@frames, rest)
        frame

      [] ->
        nil
    end
  end

  defp update(fun) do
    case Process.get(@frames, []) do
      [frame | rest] -> Process.put(@frames, [fun.(frame) | rest])
      [] -> :ok
    end
  end
end
