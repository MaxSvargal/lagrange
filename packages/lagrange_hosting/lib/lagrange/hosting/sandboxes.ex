defmodule Lagrange.Hosting.Sandboxes do
  @moduledoc """
  Releases the sandbox a detached attachment provisioned (`sandbox/FR-251`).

  `config :lagrange_hosting, Lagrange.Hosting.Sandboxes, impl:` names a replacement for
  tests; unconfigured, `Lagrange.Hosting.Destroy` releases and the registry
  answers whether a sandbox still runs.
  """
  @moduledoc tier: :extension

  @callback release(ref :: String.t()) :: :ok | {:error, term()}
  @callback running?(ref :: String.t()) :: boolean()
  @callback fail_next_releases(ref :: String.t(), pos_integer() | :infinity, reason :: term()) ::
              :ok

  @spec release(String.t()) :: :ok | {:error, term()}
  def release(ref) when is_binary(ref) do
    case impl() do
      nil -> Lagrange.Hosting.Destroy.destroy_sandbox(ref)
      impl -> impl.release(ref)
    end
  end

  @spec running?(String.t()) :: boolean()
  def running?(ref) when is_binary(ref) do
    case impl() do
      nil -> registered?(ref)
      impl -> impl.running?(ref)
    end
  end

  @doc "Makes the next `count` releases of `ref` fail with `reason`; only a configured double can."
  @spec fail_next_releases(String.t(), pos_integer() | :infinity, term()) :: :ok
  def fail_next_releases(ref, count, reason) do
    case impl() do
      nil ->
        raise ArgumentError, "failing a release needs a configured Lagrange.Hosting.Sandboxes"

      impl ->
        impl.fail_next_releases(ref, count, reason)
    end
  end

  defp registered?(ref) do
    case Ash.get(Lagrange.Hosting.SandboxRecord, ref, authorize?: false, not_found_error?: false) do
      {:ok, record} -> not is_nil(record)
      {:error, _} -> false
    end
  end

  defp impl,
    do: :lagrange_hosting |> Lagrange.Config.get_env(__MODULE__, []) |> Keyword.get(:impl)
end
