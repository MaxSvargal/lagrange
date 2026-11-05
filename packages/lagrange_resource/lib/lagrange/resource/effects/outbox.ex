defmodule Lagrange.Resource.Effects.Outbox do
  @moduledoc """
  The application's outbox, named by `config :lagrange_resource, :effects_outbox`
  (`platform/FR-021`, `platform/FR-004`).
  """
  @moduledoc tier: :extension

  @type entry :: %{
          effect: atom(),
          key: String.t(),
          resource: module(),
          action: atom() | nil,
          tenant_id: String.t() | nil,
          payload: map(),
          retry: pos_integer()
        }

  @doc "Records `entry` in the caller's transaction; a second entry for one effect and key is a duplicate."
  @callback record(entry()) :: {:ok, :recorded | :duplicate} | {:error, term()}

  @doc """
  Whether a run exists for `effect` and `key` in `tenant_id`; `nil` for a
  platform effect. A tenant effect asked about without a tenant raises
  (`platform/FR-140`).
  """
  @callback recorded?(effect :: atom(), key :: String.t(), tenant_id :: String.t() | nil) ::
              boolean()

  @doc "Makes one attempt at each run that is due, in the calling process."
  @callback run_due() :: :ok
end
