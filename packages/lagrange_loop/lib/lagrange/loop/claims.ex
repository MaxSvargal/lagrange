defmodule Lagrange.Loop.Claims do
  @moduledoc """
  The claims on changes (`coding-loop/FR-241`): one ref
  `refs/claims/<change>` per claimed change on the remote that holds the
  requirement id claims, pushed without force, so a loop and a lane never
  both start one change. A claim older than an hour whose holder is on
  this host and gone (for a loop, its checkout or its watch process)
  counts as none and is replaced under a lease, once.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.IdClaims

  @prefix "refs/claims/"
  @lapse 3600

  @doc "The claimant name of the watch of the checkout at `root`."
  @spec loop(Path.t()) :: String.t()
  def loop(root), do: "loop:" <> Path.expand(root)

  @doc "The live claims of `root`'s remote with their holders, `%{change => holder}`; none when it does not answer."
  @spec read(Path.t()) :: %{String.t() => String.t()}
  def read(root) do
    with remote when is_binary(remote) <- IdClaims.remote(root),
         {:ok, changes} <- IdClaims.list(root, remote, @prefix) do
      for change <- changes,
          info = IdClaims.info(root, remote, change, @prefix),
          not lapsed?(info),
          into: %{},
          do: {change, holder(info)}
    else
      _ -> %{}
    end
  end

  @doc """
  Claims `change` for `claimant`: `:ok` (also when the claimant already
  holds it or the root has no claims remote), `{:taken, holder}`, or
  `:error` when the remote does not answer.
  """
  @spec claim(Path.t(), String.t(), String.t()) :: :ok | {:taken, String.t()} | :error
  def claim(root, change, claimant) do
    case IdClaims.remote(root) do
      nil -> :ok
      remote -> claim(root, remote, change, claimant)
    end
  end

  defp claim(root, remote, change, claimant) do
    case IdClaims.claim(root, remote, change, claimant, @prefix) do
      :taken -> held(root, remote, change, claimant)
      result -> result
    end
  end

  defp held(root, remote, change, claimant) do
    case IdClaims.info(root, remote, change, @prefix) do
      nil ->
        :error

      info ->
        holder = holder(info)

        cond do
          mine?(holder, claimant) ->
            :ok

          lapsed?(info) ->
            case IdClaims.replace(root, remote, change, claimant, info.sha, @prefix) do
              :taken -> {:taken, holder}
              result -> result
            end

          true ->
            {:taken, holder}
        end
    end
  end

  @doc """
  Drops the claim on `change` when `claimant` holds it, or whoever holds it
  with `force?`: `:ok` when none stands, `{:dropped, holder}`,
  `{:taken, holder}`, or `:error` when the remote does not answer.
  """
  @spec release(Path.t(), String.t(), String.t(), boolean()) ::
          :ok | {:dropped, String.t()} | {:taken, String.t()} | :error
  def release(root, change, claimant, force? \\ false) do
    case IdClaims.remote(root) do
      nil -> :ok
      remote -> drop(root, remote, change, claimant, force?)
    end
  end

  defp drop(root, remote, change, claimant, force?) do
    with {:ok, changes} <- IdClaims.list(root, remote, @prefix),
         true <- change in changes,
         %{} = info <- IdClaims.info(root, remote, change, @prefix) do
      holder = holder(info)

      cond do
        not (force? or mine?(holder, claimant)) -> {:taken, holder}
        IdClaims.release(root, remote, change, @prefix) == :ok -> {:dropped, holder}
        true -> :error
      end
    else
      false -> :ok
      _ -> :error
    end
  end

  @doc "Whether `holder` (`claimant on host`, as `read/1` gives it) is `claimant` on this host."
  @spec mine?(String.t(), String.t()) :: boolean()
  def mine?(holder, claimant), do: holder == "#{claimant} on #{host()}"

  defp holder(info), do: "#{info.branch} on #{info.host}"

  defp lapsed?(%{time: %DateTime{} = time, host: host} = info) do
    DateTime.diff(DateTime.utc_now(), time) > @lapse and host == host() and gone?(info)
  end

  defp lapsed?(_info), do: false

  defp gone?(%{branch: "loop:" <> root} = info),
    do: not File.dir?(root) or not running?(info[:pid])

  defp gone?(%{branch: branch, root: root}) when is_binary(root) do
    not File.dir?(root) or
      not match?(
        {_, 0},
        System.cmd("git", ["rev-parse", "--verify", "-q", "refs/heads/" <> branch],
          cd: root,
          stderr_to_stdout: true
        )
      )
  end

  defp gone?(_info), do: false

  defp running?(pid) when is_binary(pid) do
    not String.match?(pid, ~r/\A\d+\z/) or
      match?({_, 0}, System.cmd("ps", ["-p", pid], stderr_to_stdout: true))
  end

  defp running?(nil), do: true

  defp host, do: System.cmd("hostname", []) |> elem(0) |> String.trim()
end
