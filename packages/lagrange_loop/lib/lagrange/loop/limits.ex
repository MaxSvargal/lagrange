defmodule Lagrange.Loop.Limits do
  @moduledoc """
  The machine's limit of loops at once (`coding-loop/FR-012`), which the
  watch obeys before it starts a loop (`coding-loop/FR-016`). An unset
  limit defaults to the smaller of the cores and the memory runs may hold
  over the profile's `run_memory` (`coding-loop/FR-321`): the `MemoryMax`
  of `lagrange-runs.slice` when the user manager gives one in bytes, else
  the host's memory.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.{Item, Loop, Setting}

  @slice "lagrange-runs.slice"
  @run_memory 2 * 1024 * 1024 * 1024
  @limit_wait "the machine's limit of "
  @share_wait "waiting: share "

  @doc "The user slice run and gate units live in (`deployment/FR-349`)."
  @spec slice() :: String.t()
  def slice, do: @slice

  @doc "The limit of turns at once, or `nil` when none is set."
  @spec turns() :: pos_integer() | nil
  def turns do
    case Ash.get(Setting, "turns") do
      {:ok, %{value: v}} when is_binary(v) -> String.to_integer(v)
      _ -> nil
    end
  end

  @doc """
  The limit the watch obeys: the one set, else `default/1` with `:cores`
  (default the online schedulers), `:run_memory` and the memory read from
  the run slice through the `systemctl` on `:path`, else `:total` (default
  the host's memory).
  """
  @spec limit(keyword()) :: pos_integer()
  def limit(opts \\ []) do
    turns() ||
      default(
        cores: Keyword.get_lazy(opts, :cores, &System.schedulers_online/0),
        memory: slice_memory(opts[:path]) || Keyword.get_lazy(opts, :total, &total_memory/0),
        run_memory: opts[:run_memory]
      )
  end

  @doc "The smaller of `:cores` and `:memory` over `:run_memory`, at least 1; `:cores` with no memory."
  @spec default(keyword()) :: pos_integer()
  def default(opts) do
    cores = Keyword.fetch!(opts, :cores)

    case opts[:memory] do
      memory when is_integer(memory) ->
        max(min(cores, div(memory, opts[:run_memory] || @run_memory)), 1)

      _ ->
        cores
    end
  end

  @doc """
  The host's 5-minute load average (`coding-loop/FR-431`): the second field
  of `/proc/loadavg`, else of `sysctl -n vm.loadavg`; `nil` when neither
  reads. `:loadavg` is the file and `:path` where `sysctl` is found.
  """
  @spec load(keyword()) :: float() | nil
  def load(opts \\ []) do
    with {:ok, text} <- File.read(opts[:loadavg] || "/proc/loadavg"),
         [_, five | _] <- String.split(text),
         {load, ""} <- Float.parse(five) do
      load
    else
      _ -> sysctl_load(opts[:path])
    end
  end

  defp sysctl_load(path) do
    exe =
      if path,
        do: :os.find_executable(~c"sysctl", String.to_charlist(path)),
        else: :os.find_executable(~c"sysctl")

    with true <- is_list(exe),
         {out, 0} <-
           System.cmd(List.to_string(exe), ["-n", "vm.loadavg"], stderr_to_stdout: true),
         [_, five | _] <- out |> String.replace(["{", "}"], "") |> String.split(),
         {load, ""} <- Float.parse(five) do
      load
    else
      _ -> nil
    end
  end

  defp slice_memory(nil), do: nil

  defp slice_memory(path) do
    with exe when is_list(exe) <- :os.find_executable(~c"systemctl", String.to_charlist(path)),
         {out, 0} <-
           System.cmd(
             List.to_string(exe),
             ["--user", "show", @slice, "-p", "MemoryMax", "--value"],
             stderr_to_stdout: true
           ),
         bytes when is_integer(bytes) <- bytes(out) do
      bytes
    else
      _ -> nil
    end
  end

  defp total_memory do
    with {:ok, info} <- File.read("/proc/meminfo"),
         [_, kb] <- Regex.run(~r/^MemTotal:\s+(\d+) kB$/m, info) do
      String.to_integer(kb) * 1024
    else
      _ ->
        case System.cmd("sysctl", ["-n", "hw.memsize"], stderr_to_stdout: true) do
          {out, 0} -> bytes(out)
          _ -> nil
        end
    end
  rescue
    ErlangError -> nil
  end

  defp bytes(text) do
    case Integer.parse(String.trim(text)) do
      {n, ""} -> n
      _ -> nil
    end
  end

  @doc """
  The other repositories of the loop database that hold or want a slot
  (`coding-loop/FR-522`), by repository root: `running`, their loops with no
  outcome, and `waiting`, whether their watch's last tick left a change
  waiting on the limit or on its share.
  """
  @spec holders(Path.t()) :: %{Path.t() => %{running: non_neg_integer(), waiting: boolean()}}
  def holders(root) do
    running =
      Loop
      |> Ash.Query.filter(repo_root != ^root and is_nil(outcome))
      |> Ash.read!()
      |> Enum.frequencies_by(& &1.repo_root)

    waiting =
      Item
      |> Ash.Query.filter(
        repo_root != ^root and kind == "wait" and is_nil(closed_at) and
          (contains(reason, @limit_wait) or contains(reason, @share_wait))
      )
      |> Ash.read!()
      |> MapSet.new(& &1.repo_root)

    for repo <- Enum.uniq(Map.keys(running) ++ MapSet.to_list(waiting)), into: %{} do
      {repo, %{running: Map.get(running, repo, 0), waiting: MapSet.member?(waiting, repo)}}
    end
  end

  @doc """
  The host profile's `order` (`coding-loop/FR-1918`) applied to `holders`
  from `root`: `ahead`, the repositories listed before `root` that wait for
  a slot, and `behind`, every repository listed after it. A repository the
  order does not name comes after every one it names.
  """
  @spec order(Path.t(), map(), [String.t()]) :: %{ahead: [Path.t()], behind: [Path.t()]}
  def order(root, holders, order) do
    rank = fn repo -> Enum.find_index(order, &(&1 == Path.basename(repo))) || length(order) end
    mine = rank.(root)

    %{
      ahead: for({repo, %{waiting: true}} <- holders, rank.(repo) < mine, do: repo),
      behind: for({repo, _} <- holders, rank.(repo) > mine, do: repo)
    }
  end

  @doc "The wait line of a repository behind `ahead`, repositories the order serves first."
  @spec behind_wait([Path.t()]) :: String.t()
  def behind_wait(ahead),
    do:
      "waiting behind #{Enum.map_join(ahead, ", ", &Path.basename/1)}, first in the host's order"

  @doc "The start of the wait line at the machine's limit."
  @spec limit_wait(pos_integer()) :: String.t()
  def limit_wait(limit), do: "#{@limit_wait}#{limit} loops at once"

  @doc """
  The share of `limit` of one repository when the `holders` of `holders/1`
  hold or want slots beside it: the limit over the repositories, at least 1.
  """
  @spec share(pos_integer(), map()) :: pos_integer()
  def share(limit, holders) do
    repos = 1 + Enum.count(holders, fn {_, h} -> h.running > 0 or h.waiting end)
    max(1, div(limit, repos))
  end

  @doc "The wait line of a repository under its share at the limit."
  @spec share_wait(pos_integer(), pos_integer(), map()) :: String.t()
  def share_wait(share, limit, holders) do
    held =
      holders
      |> Enum.filter(fn {_, h} -> h.running > 0 end)
      |> Enum.sort_by(fn {repo, h} -> {-h.running, repo} end)
      |> Enum.map_join(", ", fn {repo, h} -> "#{Path.basename(repo)}: #{h.running}" end)

    "#{@share_wait}#{share} of #{limit}, held by #{held}"
  end

  @doc """
  The wait line of a repository at or over its share while `starved`, other
  repositories under it, wait.
  """
  @spec over_share_wait(pos_integer(), pos_integer(), [{Path.t(), map()}]) :: String.t()
  def over_share_wait(share, limit, starved) do
    names =
      Enum.map_join(starved, ", ", fn {repo, h} -> "#{Path.basename(repo)}: #{h.running}" end)

    "#{@share_wait}#{share} of #{limit} reached, left to #{names} under its share"
  end

  @doc "Sets the limit of turns at once; `nil` clears it."
  @spec set_turns(pos_integer() | nil) :: :ok
  def set_turns(nil) do
    case Ash.get(Setting, "turns") do
      {:ok, setting} -> Ash.destroy!(setting)
      _ -> :ok
    end

    :ok
  end

  def set_turns(n) when is_integer(n) and n > 0 do
    Ash.create!(Setting, %{key: "turns", value: Integer.to_string(n)}, action: :put)
    :ok
  end
end
