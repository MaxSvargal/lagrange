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
         {:ok, infos} <- IdClaims.infos(root, remote, @prefix) do
      for {change, info} <- infos,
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
  `:error` when the remote does not answer. With `named: true` the claimant
  is a branch named from any checkout (`coding-loop/FR-391`): the claim
  records no checkout and belongs to the branch on any host.
  """
  @spec claim(Path.t(), String.t(), String.t(), keyword()) :: :ok | {:taken, String.t()} | :error
  def claim(root, change, claimant, opts \\ []) do
    case IdClaims.remote(root) do
      nil -> :ok
      remote -> claim(root, remote, change, claimant, opts[:named] == true)
    end
  end

  defp claim(root, remote, change, claimant, named?) do
    case IdClaims.claim(root, remote, change, claimant, @prefix, fields(named?)) do
      :taken -> held(root, remote, change, claimant, named?)
      result -> result
    end
  end

  defp fields(true), do: [checkout: ""]
  defp fields(false), do: []

  defp held(root, remote, change, claimant, named?) do
    case IdClaims.info(root, remote, change, @prefix) do
      nil ->
        :error

      info ->
        holder = holder(info)

        cond do
          owns?(holder, claimant, named?) ->
            :ok

          lapsed?(info) ->
            case IdClaims.replace(
                   root,
                   remote,
                   change,
                   claimant,
                   info.sha,
                   @prefix,
                   fields(named?)
                 ) do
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
  `{:taken, holder}`, or `:error` when the remote does not answer. With
  `named: true` the claimant is a branch, matched on any host.
  """
  @spec release(Path.t(), String.t(), String.t(), boolean(), keyword()) ::
          :ok | {:dropped, String.t()} | {:taken, String.t()} | :error
  def release(root, change, claimant, force? \\ false, opts \\ []) do
    case IdClaims.remote(root) do
      nil -> :ok
      remote -> drop(root, remote, change, claimant, force?, opts[:named] == true)
    end
  end

  defp drop(root, remote, change, claimant, force?, named?) do
    with {:ok, changes} <- IdClaims.list(root, remote, @prefix),
         true <- change in changes,
         %{} = info <- IdClaims.info(root, remote, change, @prefix) do
      holder = holder(info)

      cond do
        not (force? or owns?(holder, claimant, named?)) -> {:taken, holder}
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

  defp owns?(holder, claimant, true), do: hd(String.split(holder, " on ", parts: 2)) == claimant
  defp owns?(holder, claimant, false), do: mine?(holder, claimant)

  @doc """
  Why `name` cannot be claimed for (`coding-loop/FR-391`): not a valid branch
  name, or the watch's own `loop:` form; nil when it can.
  """
  @spec name_error(Path.t(), String.t()) :: String.t() | nil
  def name_error(root, name) do
    valid? =
      not String.starts_with?(name, "loop:") and
        match?(
          {_, 0},
          System.cmd("git", ["check-ref-format", "--branch", name],
            cd: root,
            stderr_to_stdout: true
          )
        )

    unless valid?, do: "#{inspect(name)} is not a branch name to claim for"
  end

  defp holder(info), do: "#{info.branch} on #{info.host}"

  defp lapsed?(%{time: %DateTime{} = time, host: host} = info) do
    DateTime.diff(DateTime.utc_now(), time) > @lapse and host == host() and gone?(info)
  end

  defp lapsed?(_info), do: false

  defp gone?(%{branch: "loop:" <> root} = info),
    do: not File.dir?(root) or not running?(info[:pid])

  defp gone?(%{branch: branch, root: root}) when is_binary(root) do
    not File.dir?(root) or is_nil(Lagrange.Loop.Git.commit(root, "refs/heads/" <> branch))
  end

  defp gone?(_info), do: false

  defp running?(pid) when is_binary(pid) do
    not String.match?(pid, ~r/\A\d+\z/) or
      match?({_, 0}, System.cmd("ps", ["-p", pid], stderr_to_stdout: true))
  end

  defp running?(nil), do: true

  defp host, do: System.cmd("hostname", []) |> elem(0) |> String.trim()
end
