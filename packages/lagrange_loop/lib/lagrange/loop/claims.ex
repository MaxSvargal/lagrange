defmodule Lagrange.Loop.Claims do
  @moduledoc """
  The claims on changes (`coding-loop/FR-241`): one ref
  `refs/claims/<change>` per claimed change on the remote that holds the
  requirement id claims, pushed without force, so a loop and a lane never
  both start one change. A remote that does not answer counts as no claims.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.IdClaims

  @prefix "refs/claims/"

  @doc "The claimant name of the watch of the checkout at `root`."
  @spec loop(Path.t()) :: String.t()
  def loop(root), do: "loop:" <> Path.expand(root)

  @doc "The claimed changes of `root`'s remote with their holders, `%{change => holder}`."
  @spec read(Path.t()) :: %{String.t() => String.t()}
  def read(root) do
    with remote when is_binary(remote) <- IdClaims.remote(root),
         {:ok, changes} <- IdClaims.list(root, remote, @prefix) do
      Map.new(changes, &{&1, IdClaims.holder(root, remote, &1, @prefix) || "an unknown holder"})
    else
      _ -> %{}
    end
  end

  @doc """
  Claims `change` for `claimant`: `:ok` (also when the claimant already
  holds it or no remote answers), or `{:taken, holder}`.
  """
  @spec claim(Path.t(), String.t(), String.t()) :: :ok | {:taken, String.t()}
  def claim(root, change, claimant) do
    case IdClaims.remote(root) do
      nil ->
        :ok

      remote ->
        case IdClaims.claim(root, remote, change, claimant, @prefix) do
          :taken -> taken(root, remote, change, claimant)
          _ -> :ok
        end
    end
  end

  defp taken(root, remote, change, claimant) do
    holder = IdClaims.holder(root, remote, change, @prefix) || "an unknown holder"
    if mine?(holder, claimant), do: :ok, else: {:taken, holder}
  end

  @doc "Drops `claimant`'s claim on `change`: `:ok`, or `{:taken, holder}` when another holds it."
  @spec release(Path.t(), String.t(), String.t()) :: :ok | {:taken, String.t()}
  def release(root, change, claimant) do
    with remote when is_binary(remote) <- IdClaims.remote(root),
         holder when is_binary(holder) <- IdClaims.holder(root, remote, change, @prefix) do
      if mine?(holder, claimant) do
        IdClaims.release(root, remote, change, @prefix)
      else
        {:taken, holder}
      end
    else
      _ -> :ok
    end
  end

  @doc "Whether `holder` (`claimant on host`, as `read/1` gives it) is `claimant` on this host."
  @spec mine?(String.t(), String.t()) :: boolean()
  def mine?(holder, claimant) do
    {host, _} = System.cmd("hostname", [])
    holder == "#{claimant} on #{String.trim(host)}"
  end
end
