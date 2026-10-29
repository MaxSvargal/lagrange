defmodule Lagrange.Hosting.OperationLog do
  @moduledoc """
  The one writer of `Lagrange.Hosting.OperationRecord` rows.

  Each lifecycle path builds its own attribution and names its own failure
  classifier; this module turns that and the operation's result into a row
  and writes it. `DataStore` classifies every failure `:mechanism_error`,
  while provision, destroy and lifecycle use `Provision.classify/1`, so the
  classifier stays the caller's.

  A failed write is logged, never raised: an audit row must not fail a
  successful operation, nor crash a failed one and lose its cause.
  """

  require Logger

  @typedoc "What the operation returned. Any `{:error, reason}` is a failure."
  @type result :: :ok | {:ok, term()} | {:error, term()}

  @typedoc "Maps a failure reason onto its cause and a detail."
  @type classify :: (term() -> {atom(), String.t() | nil})

  @doc """
  Writes one operation record for `action` and returns `:ok`.

  `attribution` holds every field of the row except `action`, `result` and
  the failure fields: the refs, `duration_ms`, `occurred_at` where the
  caller stamps it, and a `failure_detail` a successful row may carry. On a
  failure `classify` supplies `failure_reason` and `failure_detail`.
  """
  @spec record(atom(), map(), result(), classify()) :: :ok
  def record(action, attribution, result, classify)
      when is_atom(action) and is_map(attribution) and is_function(classify, 1) do
    attrs =
      attribution
      |> Map.put(:action, action)
      |> Map.merge(outcome(result, classify))

    case Ash.create(Lagrange.Hosting.OperationRecord, attrs, action: :record, authorize?: false) do
      {:ok, _} -> :ok
      {:error, error} -> failed(action, attribution, error)
    end
  rescue
    error -> failed(action, attribution, error)
  end

  defp outcome({:error, reason}, classify) do
    {cause, detail} = classify.(reason)
    %{result: :failure, failure_reason: cause, failure_detail: detail}
  end

  defp outcome(_ok, _classify), do: %{result: :success}

  defp failed(action, attribution, error) do
    Logger.error(
      "failed to write #{action} operation record" <>
        subject(attribution) <> ": #{inspect(error)}"
    )

    :ok
  end

  defp subject(%{sandbox_ref: ref}) when not is_nil(ref), do: " for #{ref}"
  defp subject(_attribution), do: ""
end
