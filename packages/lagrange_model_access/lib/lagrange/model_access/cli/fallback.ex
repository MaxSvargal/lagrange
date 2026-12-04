defmodule Lagrange.ModelAccess.Cli.Fallback do
  @moduledoc """
  A tier's fallback binding across harness kinds (`model-access/FR-080`),
  crossed inside one `Lagrange.ModelAccess.Cli.Invoke.invoke_metered/5`.

    1. The tier's kind is unavailable, or held after a refusal: the fallback
       launches instead, unless it is unavailable too.
    2. The tier's kind refuses for `:quota` or `:rate_limit` before its
       first tool call: what arrived is metered, then the fallback launches
       the same prompt in a fresh session.
    3. Otherwise the answer is returned as it came.

  A refused kind is held for the refusal's `retry_after_ms` (a minute when
  it names none), so the stage's own retry starts on the fallback. A
  crossing emits `[:lagrange, :model_access, :fallback]` and the invocation
  carries `:kind_asked`, `:kind_served` and `:fallback_reason`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.ModelAccess.Backend.Refusal
  alias Lagrange.ModelAccess.Cli.Codex
  alias Lagrange.ModelAccess.Cli.Events

  @crossed [:lagrange, :model_access, :fallback]
  @held_ms 60_000
  @crossing_refusals [:quota, :rate_limit]

  @doc "Every telemetry event this module emits."
  @spec events() :: [[atom()]]
  def events, do: [@crossed]

  @doc """
  Runs `launch` (one metered launch of `opts`) for a tier whose fallback
  binding is `fallback` (`provider:`, `model:`, `effort:`).
  """
  @spec invoke((keyword() -> term()), module(), keyword(), keyword()) :: term()
  def invoke(launch, driver, opts, fallback) do
    asked = Codex.kind(Keyword.get(opts, :provider))
    backup = backup(opts, fallback)
    served = Codex.kind(Keyword.get(backup, :provider))

    case unavailable(driver, asked) do
      nil ->
        opts |> launch.() |> after_primary(launch, backup, asked, served)

      reason ->
        if unavailable(driver, served),
          do: opts |> launch.() |> tagged(asked, asked, nil),
          else: cross(launch, backup, asked, served, reason)
    end
  end

  defp after_primary(answer, launch, backup, asked, served) do
    case refusal(answer) do
      {:before_tools, %Refusal{reason: reason} = refusal} ->
        hold(asked, refusal)
        cross(launch, backup, asked, served, reason)

      {:after_tools, refusal} ->
        hold(asked, refusal)
        tagged(answer, asked, asked, nil)

      nil ->
        tagged(answer, asked, asked, nil)
    end
  end

  defp cross(launch, backup, asked, served, reason) do
    :telemetry.execute(@crossed, %{count: 1}, %{
      asked: asked,
      served: served,
      reason: reason
    })

    backup |> launch.() |> tagged(asked, served, reason)
  end

  defp tagged({:ok, %{} = invocation}, asked, served, reason),
    do:
      {:ok,
       Map.merge(invocation, %{kind_asked: asked, kind_served: served, fallback_reason: reason})}

  defp tagged(answer, _asked, _served, _reason), do: answer

  # ⚠️ A fresh session: the refused kind may have opened the preset one.
  defp backup(opts, fallback) do
    opts
    |> Keyword.drop([:resume_session_id, :fallback_model, :provider])
    |> then(fn opts ->
      if Keyword.has_key?(opts, :session_id),
        do: Keyword.put(opts, :session_id, Ash.UUID.generate()),
        else: opts
    end)
    |> Keyword.merge(Keyword.take(fallback, [:provider, :model, :effort]))
  end

  defp unavailable(driver, kind) do
    if held?(kind) do
      :held
    else
      with true <- Code.ensure_loaded?(driver) and function_exported?(driver, :availability, 1),
           %{available?: false, reason: reason} <- driver.availability(kind) do
        reason
      else
        _able -> nil
      end
    end
  end

  defp refusal(answer) do
    with events when is_list(events) <- events(answer),
         %{} = result <- Wire.result(events),
         {{:refused, %Refusal{reason: reason} = refusal}, _account}
         when reason in @crossing_refusals <- Events.classify_result(Wire.raw(result)) do
      if tool_called?(events), do: {:after_tools, refusal}, else: {:before_tools, refusal}
    else
      _no_refusal -> nil
    end
  end

  defp events({:ok, %{events: events}}), do: events
  defp events({:interrupted, _reason, events}), do: events
  defp events(_other), do: nil

  defp tool_called?(events) do
    Enum.any?(events, fn event ->
      Enum.any?(Events.tool_events(Wire.raw(event)), &(&1.status == "invoked"))
    end)
  end

  defp hold(kind, %Refusal{retry_after_ms: ms}) do
    :persistent_term.put({__MODULE__, kind}, now() + (ms || @held_ms))
  end

  defp held?(kind) do
    case :persistent_term.get({__MODULE__, kind}, nil) do
      ends when is_integer(ends) -> ends > now()
      nil -> false
    end
  end

  defp now, do: System.monotonic_time(:millisecond)
end
