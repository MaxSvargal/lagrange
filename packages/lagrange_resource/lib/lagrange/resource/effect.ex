defmodule Lagrange.Resource.Effect do
  @moduledoc """
  What a declared effect runs (`platform/FR-021`). `payload` is the recorded
  map with string keys; `context` holds `:effect`, `:key`, `:run_id`,
  `:attempt`, `:resource`, `:action` and `:tenant_id`. The key is the
  idempotency key to hand an external service.
  """
  @moduledoc tier: :extension

  @callback run(payload :: map(), context :: map()) :: :ok | {:ok, term()} | {:error, term()}
end
