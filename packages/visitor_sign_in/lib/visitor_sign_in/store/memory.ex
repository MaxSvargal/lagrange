defmodule VisitorSignIn.Store.Memory do
  @moduledoc "A `VisitorSignIn.Store` in one process's memory (`accounts/FR-097`)."
  @behaviour VisitorSignIn.Store

  use Agent

  @doc "Starts an empty store; use it as `{VisitorSignIn.Store.Memory, pid}`."
  def start_link(opts \\ []), do: Agent.start_link(fn -> %{entries: %{}, hits: %{}} end, opts)

  @impl true
  def put(pid, kind, key, value, subject, expires_at) do
    entry = %{value: value, subject: subject, expires_at: expires_at, used?: false}
    Agent.update(pid, &put_in(&1, [:entries, {kind, key}], entry))
  end

  @impl true
  def peek(pid, kind, key, now), do: Agent.get(pid, &read(&1, kind, key, now))

  @impl true
  def spend(pid, kind, key, now) do
    Agent.get_and_update(pid, fn state ->
      case read(state, kind, key, now) do
        {:ok, _value} = ok -> {ok, put_in(state, [:entries, {kind, key}, :used?], true)}
        refused -> {refused, state}
      end
    end)
  end

  @impl true
  def claim(pid, kind, key, expires_at) do
    Agent.get_and_update(pid, fn state ->
      if Map.has_key?(state.entries, {kind, key}),
        do: {{:error, :replayed}, state},
        else:
          {:ok,
           put_in(state, [:entries, {kind, key}], %{
             value: true,
             subject: nil,
             expires_at: expires_at,
             used?: true
           })}
    end)
  end

  @impl true
  def touch(pid, kind, key, expires_at) do
    Agent.update(pid, fn state ->
      if Map.has_key?(state.entries, {kind, key}),
        do: put_in(state, [:entries, {kind, key}, :expires_at], expires_at),
        else: state
    end)
  end

  @impl true
  def hit(pid, kind, key, now, window) do
    Agent.get_and_update(pid, fn state ->
      hits = [now | for(at <- Map.get(state.hits, {kind, key}, []), at > now - window, do: at)]
      {length(hits), put_in(state, [:hits, {kind, key}], hits)}
    end)
  end

  @impl true
  def drop_subject(pid, kind, subject) do
    Agent.update(pid, fn state ->
      entries =
        Map.new(state.entries, fn
          {{^kind, _key} = id, %{subject: ^subject} = entry} -> {id, %{entry | used?: true}}
          other -> other
        end)

      %{state | entries: entries}
    end)
  end

  defp read(state, kind, key, now) do
    case state.entries[{kind, key}] do
      nil -> {:error, :invalid}
      %{used?: true} -> {:error, :replayed}
      %{expires_at: at} when at <= now -> {:error, :expired}
      %{value: value} -> {:ok, value}
    end
  end
end
