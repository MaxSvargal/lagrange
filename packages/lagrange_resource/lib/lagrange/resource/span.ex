defmodule Lagrange.Resource.Span do
  @moduledoc """
  The span emitter and metadata builder every declared kind uses
  (`observability/FR-001`, design D2). The platform's observability context
  delegates here, so a platform context emits without naming this layer.
  """

  @keys [
    :tenant_id,
    :run_id,
    :stage_id,
    :flow,
    :step,
    :item,
    :action,
    :effect,
    :model,
    :tool,
    :port,
    :callback,
    :check,
    :verdict,
    :gate,
    :decision,
    :attempt,
    :outcome,
    :actor_kind,
    :error_kind
  ]

  @tenant_slot {__MODULE__, :reported_tenant}

  @type metadata :: %{optional(atom()) => String.t() | atom() | integer() | boolean()}

  @doc "The keys `metadata/1` keeps."
  @spec keys() :: [atom()]
  def keys, do: @keys

  @doc "Keeps the closed key set; any value not an id, atom, integer or boolean reads `:redacted`."
  @spec metadata(map() | keyword()) :: metadata()
  def metadata(values) do
    for {key, value} <- values, key in @keys, value != nil, into: %{} do
      {key, safe(key, value)}
    end
  end

  defp safe(_key, value) when is_atom(value) or is_integer(value) or is_boolean(value), do: value

  defp safe(key, value) when key in [:tenant_id, :run_id, :stage_id] and is_binary(value) do
    case Ecto.UUID.cast(value) do
      {:ok, uuid} -> uuid
      :error -> :redacted
    end
  end

  defp safe(:action, value) when is_binary(value) do
    if String.match?(value, ~r/\A[a-z0-9_]+(\.[a-z0-9_?!]+){2}\z/), do: value, else: :redacted
  end

  defp safe(_key, _value), do: :redacted

  @doc """
  Runs `fun`, emitting `prefix ++ [:start]`, then `prefix ++ [:stop]` with
  `duration` and `outcome` on every exit; `classify` reads the outcome from
  the result (default `outcome/1`). A raise also emits
  `prefix ++ [:exception]` with `error_kind` only, then reraises.
  """
  @spec span([atom()], map() | keyword(), (-> result), (result -> {:ok | :error, map()})) ::
          result
        when result: term()
  def span(prefix, metadata, fun, classify \\ &outcome/1)
      when is_list(prefix) and is_function(fun, 0) and is_function(classify, 1) do
    meta = metadata(metadata)
    started = System.monotonic_time()
    emit(prefix ++ [:start], %{system_time: System.system_time()}, meta)

    try do
      fun.()
    rescue
      exception ->
        stop(prefix, started, meta, :error, %{error_kind: exception.__struct__})

        emit(
          prefix ++ [:exception],
          %{count: 1},
          Map.put(meta, :error_kind, exception.__struct__)
        )

        reraise exception, __STACKTRACE__
    catch
      kind, reason ->
        stop(prefix, started, meta, :error, %{error_kind: kind})
        emit(prefix ++ [:exception], %{count: 1}, Map.put(meta, :error_kind, kind))
        :erlang.raise(kind, reason, __STACKTRACE__)
    else
      result ->
        {outcome, extra} = classify.(result)
        stop(prefix, started, meta, outcome, extra)
        result
    end
  end

  @doc "`:ok` or `:error` for a body's result, with its `error_kind` when an atom names it."
  @spec outcome(term()) :: {:ok | :error, map()}
  def outcome({:error, reason}), do: {:error, error_kind(reason)}
  def outcome(:error), do: {:error, %{}}
  def outcome({:retry, reason}), do: {:error, error_kind(reason)}
  def outcome(_result), do: {:ok, %{}}

  defp error_kind(reason) when is_atom(reason), do: %{error_kind: reason}
  defp error_kind(%{__exception__: true, __struct__: module}), do: %{error_kind: module}
  defp error_kind(_reason), do: %{}

  defp stop(prefix, started, meta, outcome, extra) do
    meta = meta |> Map.merge(metadata(extra)) |> Map.put(:outcome, outcome)
    emit(prefix ++ [:stop], %{duration: System.monotonic_time() - started}, meta)
  end

  @doc "Emits one event, never raising into the caller."
  @spec emit([atom()], map(), map()) :: :ok
  def emit(event, measurements, metadata) do
    :telemetry.execute(event, measurements, metadata)
  rescue
    _ -> :ok
  end

  @doc "`:user`, `:operator`, `:system`, `:none` or `:other` for an actor or a scope."
  @spec actor_kind(term()) :: :user | :operator | :system | :none | :other
  def actor_kind(nil), do: :none
  def actor_kind(%Lagrange.Scope{actor: actor}), do: actor_kind(actor)
  def actor_kind(:system), do: :system
  def actor_kind(%{system?: true}), do: :system

  def actor_kind(%module{} = actor) do
    cond do
      Lagrange.Resource.operator?(actor) -> :operator
      resource_named?(module, :user) -> :user
      true -> :other
    end
  end

  def actor_kind(_actor), do: :other

  defp resource_named?(module, name) do
    Ash.Resource.Info.resource?(module) and Ash.Resource.Info.short_name(module) == name
  end

  @doc "Opens an action span's tenant slot; `report_tenant/1` fills the innermost one."
  @spec open_action() :: :ok
  def open_action do
    Process.put(@tenant_slot, [nil | Process.get(@tenant_slot, [])])
    :ok
  end

  @doc "Hands the tenant of the action now running to the innermost open action span."
  @spec report_tenant(term()) :: :ok
  def report_tenant(tenant_id) when is_binary(tenant_id) do
    case Process.get(@tenant_slot) do
      [_ | rest] -> Process.put(@tenant_slot, [tenant_id | rest])
      _none -> :ok
    end

    :ok
  end

  def report_tenant(_tenant_id), do: :ok

  @doc "Closes the innermost action span's slot, answering the tenant reported to it."
  @spec close_action() :: String.t() | nil
  def close_action do
    case Process.get(@tenant_slot) do
      [tenant_id | rest] ->
        Process.put(@tenant_slot, rest)
        tenant_id

      _none ->
        nil
    end
  end
end
