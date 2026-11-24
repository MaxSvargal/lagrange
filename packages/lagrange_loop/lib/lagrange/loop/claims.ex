defmodule Lagrange.Loop.Claims do
  @moduledoc """
  The claims on changes (`coding-loop/FR-241`): one ref
  `refs/claims/<change>` per claimed change on the remote that holds the
  requirement id claims, pushed without force, so a loop and a lane never
  both start one change. Each take and refresh records the holder branch's
  commit as `head` and the remote's `main` at the first take as `base`.
  A claim lapses and counts as none for every reader: `merged` once its
  `head` is on the remote's `main` and is not its `base`
  (`coding-loop/FR-611`), `idle` when not refreshed for `claim_lapse_hours`
  (`coding-loop/FR-344`), and `gone` when older than an hour, held on this
  host and its holder gone (for a loop, its checkout or its watch process).
  A `freeze/` holder never lapses. A lapsed claim is replaced under a lease
  by the next taker; `tend/2` deletes the merged and idle ones for the watch.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.IdClaims

  @prefix "refs/claims/"
  @gone 3600
  @idle_hours 6

  @doc "The claimant name of the watch of the checkout at `root`."
  @spec loop(Path.t()) :: String.t()
  def loop(root), do: "loop:" <> Path.expand(root)

  @doc """
  The live claims of `root`'s remote with their holders, `%{change =>
  holder}`; none when it does not answer. `:lapse_hours` overrides the
  idle lapse.
  """
  @spec read(Path.t(), keyword()) :: %{String.t() => String.t()}
  def read(root, opts \\ []) do
    case infos(root) do
      {:ok, remote, infos} ->
        merged? = merged_test(root, remote, Map.values(infos))

        for {change, info} <- infos,
            is_nil(lapse(info, merged?, opts)),
            into: %{},
            do: {change, holder(info)}

      :error ->
        %{}
    end
  end

  @doc """
  The watch's pass over the claims (`coding-loop/FR-344`,
  `coding-loop/FR-611`): refreshes each claim the watch of `root` holds,
  then deletes under its lease each claim that lapsed `merged` or `idle`,
  and returns those as `%{change, holder, host, reason, head, time}`.
  """
  @spec tend(Path.t(), keyword()) :: [map()]
  def tend(root, opts \\ []) do
    case infos(root) do
      {:ok, remote, infos} ->
        mine = loop(root)
        merged? = merged_test(root, remote, Map.values(infos))

        Enum.flat_map(infos, fn {change, info} ->
          cond do
            info.branch == mine and info.host == host() ->
              refresh(root, remote, change, info)
              []

            (reason = lapse(info, merged?, opts)) in [:merged, :idle] ->
              dropped(root, remote, change, info, reason)

            true ->
              []
          end
        end)

      :error ->
        []
    end
  end

  defp dropped(root, remote, change, info, reason) do
    case IdClaims.release(root, remote, change, @prefix, info.sha) do
      :ok ->
        [
          %{
            change: change,
            holder: info.branch,
            host: info.host,
            reason: reason,
            head: info[:head],
            time: info.time
          }
        ]

      :error ->
        []
    end
  end

  defp refresh(root, remote, change, info) do
    fields =
      [checkout: info.root || ""] ++
        if(info[:head], do: [head: info.head, base: info[:base]], else: [])

    IdClaims.replace(root, remote, change, info.branch, info.sha, @prefix, fields)
  end

  defp infos(root) do
    with remote when is_binary(remote) <- IdClaims.remote(root),
         {:ok, infos} <- IdClaims.infos(root, remote, @prefix) do
      {:ok, remote, infos}
    else
      _ -> :error
    end
  end

  @doc """
  Claims `change` for `claimant`: `:ok` (also when the claimant already
  holds it, refreshing it, or the root has no claims remote),
  `{:taken, holder}`, or `:error` when the remote does not answer. With
  `named: true` the claimant is a branch named from any checkout
  (`coding-loop/FR-391`): the claim records no checkout and belongs to the
  branch on any host.
  """
  @spec claim(Path.t(), String.t(), String.t(), keyword()) :: :ok | {:taken, String.t()} | :error
  def claim(root, change, claimant, opts \\ []) do
    case IdClaims.remote(root) do
      nil -> :ok
      remote -> claim(root, remote, change, claimant, opts[:named] == true)
    end
  end

  defp claim(root, remote, change, claimant, named?) do
    fields = fields(root, remote, claimant, named?, nil)

    case IdClaims.claim(root, remote, change, claimant, @prefix, fields) do
      :taken -> held(root, remote, change, claimant, named?)
      result -> result
    end
  end

  defp held(root, remote, change, claimant, named?) do
    case IdClaims.info(root, remote, change, @prefix) do
      nil ->
        :error

      info ->
        holder = holder(info)
        mine? = owns?(holder, claimant, named?)

        if mine? or lapse(info, merged_test(root, remote, [info]), []) do
          fields = fields(root, remote, claimant, named?, if(mine?, do: info))

          case IdClaims.replace(root, remote, change, claimant, info.sha, @prefix, fields) do
            :taken -> {:taken, holder}
            result -> result
          end
        else
          {:taken, holder}
        end
    end
  end

  # `coding-loop/FR-611`: the holder branch's commit as `head` and, at the
  # first take, the remote's `main` as `base`; a refresh keeps the `base`
  # and the checkout it recorded. The watch's own claims record neither.
  defp fields(root, remote, claimant, named?, held) do
    checkout = if named?, do: [checkout: ""], else: []

    if String.starts_with?(claimant, "loop:") do
      checkout
    else
      base = (held && held[:base]) || remote_commit(root, remote, "refs/heads/main")

      head =
        if named?,
          do: remote_commit(root, remote, "refs/heads/" <> claimant),
          else: Lagrange.Loop.Git.commit(root, "refs/heads/" <> claimant)

      checkout ++ [head: head || base, base: base]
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

  defp lapse(%{branch: "freeze/" <> _}, _merged?, _opts), do: nil

  defp lapse(info, merged?, opts) do
    age = if t = info[:time], do: DateTime.diff(DateTime.utc_now(), t)
    hours = opts[:lapse_hours] || @idle_hours

    cond do
      info[:head] && info[:base] && info.head != info.base && merged?.(info.head) -> :merged
      is_integer(age) and age > hours * 3600 -> :idle
      is_integer(age) and age > @gone and info.host == host() and gone?(info) -> :gone
      true -> nil
    end
  end

  # One read of the remote's `main`, only when some claim has a commit of
  # its own to test against it.
  defp merged_test(root, remote, infos) do
    if Enum.any?(infos, &(&1[:head] && &1[:base] && &1.head != &1.base)) do
      main = fetched_main(root, remote)

      fn head ->
        main != nil and
          match?(
            {_, 0},
            System.cmd("git", ["merge-base", "--is-ancestor", head, main],
              cd: root,
              stderr_to_stdout: true
            )
          )
      end
    else
      fn _head -> false end
    end
  end

  defp fetched_main(root, remote) do
    with {_, 0} <-
           System.cmd("git", ["fetch", "-q", "--no-tags", remote, "refs/heads/main"],
             cd: root,
             stderr_to_stdout: true,
             env: [{"GIT_TERMINAL_PROMPT", "0"}]
           ),
         {sha, 0} <- System.cmd("git", ["rev-parse", "FETCH_HEAD"], cd: root) do
      String.trim(sha)
    else
      _ -> nil
    end
  end

  defp remote_commit(root, remote, ref) do
    case System.cmd("git", ["ls-remote", remote, ref],
           cd: root,
           stderr_to_stdout: true,
           env: [{"GIT_TERMINAL_PROMPT", "0"}]
         ) do
      {out, 0} ->
        case String.split(out) do
          [sha, ^ref | _] -> sha
          _ -> nil
        end

      _ ->
        nil
    end
  end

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
