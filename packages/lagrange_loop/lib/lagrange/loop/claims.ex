defmodule Lagrange.Loop.Claims do
  @moduledoc """
  The claims on changes (`coding-loop/FR-241`): one ref
  `refs/claims/<change>` per claimed change on the remote that holds the
  requirement id claims, pushed without force, so a loop and a lane never
  both start one change. Each take and refresh records the holder branch's
  commit as `head` and the remote's `main` at the first take as `base`.
  A claim lapses and counts as none for every reader: `merged` once the
  remote's `main` holds its `head` (`Gatehouse.OpenSpec.Carried.landed?/4`)
  and it is not its `base`
  (`coding-loop/FR-611`), `idle` when not refreshed for `claim_lapse_hours`
  (`coding-loop/FR-344`) by its holder or by the watch on its heartbeat,
  and `gone` when older than an hour, held on this
  host and its holder gone (for a loop, its checkout or its watch process).
  A `freeze/` holder never lapses. A lapsed claim is replaced under a lease
  by the next taker; `tend/2` deletes the merged and idle ones for the watch.
  `check/3` refuses a change whose locks overlap a live claim's
  (`coding-loop/FR-403`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Carried, IdClaims, Tasks}
  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Locks

  @no_prompt [{"GIT_TERMINAL_PROMPT", "0"}]

  @type conflict :: %{
          lock: Locks.lock(),
          holder: String.t(),
          change: String.t(),
          ends: DateTime.t() | nil
        }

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
  def read(root, opts \\ []), do: for(c <- live(root, opts), into: %{}, do: {c.change, c.holder})

  @doc """
  The live claims of `root`'s remote with their holders and the locks they
  hold (`coding-loop/FR-402`), and the holder's `branch`, `host` and the
  `time` of the last take or refresh (`coding-loop/FR-392`), by change,
  with `ends`, when the claim lapses unless refreshed;
  none when it does not answer. `:lapse_hours` as for `read/2`.
  """
  @spec live(Path.t(), keyword()) :: [
          %{
            change: String.t(),
            holder: String.t(),
            locks: [Locks.lock()],
            branch: String.t(),
            host: String.t(),
            time: DateTime.t() | nil,
            ends: DateTime.t() | nil
          }
        ]
  def live(root, opts \\ []) do
    case infos(root) do
      {:ok, remote, infos} ->
        merged? = merged_test(root, remote, Map.values(infos))
        lapse = (opts[:lapse_hours] || @idle_hours) * 3600

        for {change, info} <- Enum.sort(infos),
            is_nil(lapse(info, merged?, opts)),
            do: %{
              change: change,
              holder: holder(info),
              locks: info[:locks] || [],
              branch: info.branch,
              host: info.host,
              time: info[:time],
              ends: info[:time] && DateTime.add(info.time, lapse)
            }

      :error ->
        []
    end
  end

  @doc """
  The watch's pass over the claims (`coding-loop/FR-344`,
  `coding-loop/FR-611`): refreshes each claim the watch of `root` holds,
  and, for its holder, each claim older than an hour whose holder shows a
  heartbeat: its branch moved past the claim's `head` (in the checkout it
  recorded on this host, else on the remote), or a process works in that
  checkout. Then deletes under its lease each claim that lapsed `merged` or
  `idle`, and returns those as `%{change, holder, host, reason, head, time}`.
  A claim of the watch on a change of `:unlock` is refreshed without
  its locks (`coding-loop/FR-10008`).
  """
  @spec tend(Path.t(), keyword()) :: [map()]
  def tend(root, opts \\ []) do
    case infos(root) do
      {:ok, remote, infos} ->
        mine = loop(root)
        merged? = merged_test(root, remote, Map.values(infos))
        unlock = opts[:unlock] || []

        alive =
          if Enum.any?(infos, fn {_, info} -> beats?(info) end),
            do: %{heads: remote_heads(root, remote), cwds: cwds()},
            else: %{heads: %{}, cwds: []}

        Enum.flat_map(infos, fn {change, info} ->
          reason = lapse(info, merged?, opts)
          beat = reason != :merged and beats?(info) and beat(info, alive)

          cond do
            info.branch == mine and info.host == host() ->
              info = if change in unlock, do: Map.put(info, :locks, []), else: info
              refresh(root, remote, change, info)
              []

            reason == :merged ->
              dropped(root, remote, change, info, reason)

            beat ->
              refresh(root, remote, change, info, beat)
              []

            reason == :idle ->
              dropped(root, remote, change, info, reason)

            true ->
              []
          end
        end)

      :error ->
        []
    end
  end

  defp beats?(%{branch: "loop:" <> _}), do: false
  defp beats?(%{branch: "freeze/" <> _}), do: false

  defp beats?(info) do
    is_struct(info[:time], DateTime) and DateTime.diff(DateTime.utc_now(), info.time) > @gone
  end

  # The holder's heartbeat: `{:alive, head}`, the head to record, or false.
  defp beat(info, alive) do
    local? = info.host == host() and is_binary(info.root) and File.dir?(info.root)

    tip =
      (local? && Git.commit(info.root, "refs/heads/" <> info.branch)) ||
        alive.heads[info.branch]

    dir = if local?, do: Path.expand(info.root) <> "/"

    cond do
      tip && info[:head] && tip != info.head -> {:alive, tip}
      local? and Enum.any?(alive.cwds, &String.starts_with?(&1, dir)) -> {:alive, info[:head]}
      true -> false
    end
  end

  # The working directory of each process this account may read, `/` ended.
  defp cwds do
    case File.ls("/proc") do
      {:ok, entries} ->
        for pid <- entries,
            String.match?(pid, ~r/\A\d+\z/),
            {:ok, cwd} <- [:file.read_link(~c"/proc/#{pid}/cwd")],
            do: to_string(cwd) <> "/"

      _ ->
        []
    end
  end

  defp remote_heads(root, remote) do
    case Git.run(root, ["ls-remote", "--heads", remote], env: @no_prompt) do
      {:ok, out} ->
        for line <- String.split(out, "\n", trim: true),
            [sha, "refs/heads/" <> branch] <- [String.split(line)],
            into: %{},
            do: {branch, sha}

      _ ->
        %{}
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
      [checkout: info.root || "", locks: info[:locks] || []] ++
        if(info[:head], do: [head: info.head, base: info[:base]], else: [])

    IdClaims.replace(root, remote, change, info.branch, info.sha, @prefix, fields)
  end

  # A refresh for another holder keeps its host and pid.
  defp refresh(root, remote, change, info, {:alive, head}) do
    fields =
      [
        checkout: info.root || "",
        locks: info[:locks] || [],
        host: info.host,
        pid: info[:pid] || ""
      ] ++
        if(head, do: [head: head, base: info[:base]], else: [])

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
  Whether the claims of `live/1` let a lane start `change` with `locks`:
  `:ok`, or `{:conflict, conflict}` with the `lock`, its `holder`
  (`claimant on host`), the `change` it holds and when it `ends`. A change does not
  conflict with its own claim, nor with those of `:except`, the changes it
  starts with.
  """
  @spec check([map()], {String.t(), [Locks.lock()]}, keyword()) :: :ok | {:conflict, conflict()}
  def check(live, {change, locks}, opts \\ []) do
    held =
      for c <- live, c.change != change, c.change not in (opts[:except] || []), do: {c, c.locks}

    case Locks.conflict(locks, held) do
      nil -> :ok
      {lock, c} -> {:conflict, %{lock: lock, holder: c.holder, change: c.change, ends: c[:ends]}}
    end
  end

  @doc "The wait line of a change `check/3` refused for `conflict`, naming the holder's expected end."
  @spec wait(conflict()) :: String.t()
  def wait(%{lock: lock, holder: holder, change: change} = c) do
    ends = if t = c[:ends], do: "; expected to end by #{Calendar.strftime(t, "%Y-%m-%d %H:%MZ")}"
    "waiting on #{Locks.describe(lock)} held by #{holder} for change #{change}#{ends}"
  end

  @doc "The line a refused start prints for `conflict`."
  @spec refusal(conflict()) :: String.t()
  def refusal(%{lock: lock, holder: holder, change: change}),
    do: "#{lock} is held by #{holder} for change #{change}"

  @doc """
  Claims `change` for `claimant`: `:ok` (also when the claimant already
  holds it, refreshing it, or the root has no claims remote),
  `{:taken, holder}`, `{:conflict, conflict}` when `check/3` refuses it,
  which writes no ref, or `:error` when the remote does not answer. The
  ref holds `:locks`, the change's claim under `root` by default;
  `:head` is the commit the claim records, else the branch's own; `:except` is `check/3`'s, and `check: false` claims a change whose run
  writes only its own texts. With `named: true` the claimant is a branch
  named from any checkout (`coding-loop/FR-391`): the claim records no
  checkout and belongs to the branch on any host.
  """
  @spec claim(Path.t(), String.t(), String.t(), keyword()) ::
          :ok | {:taken, String.t()} | {:conflict, conflict()} | :error
  def claim(root, change, claimant, opts \\ []) do
    {_, [{^change, result}]} = claim_all(root, [change], claimant, opts)
    result
  end

  @doc """
  Claims each of `changes` for `claimant` as `claim/4` does, in one call
  (`coding-loop/FR-2255`): every change is checked against one read of the
  live claims before any ref is pushed, and a change of the batch does not
  conflict with another of it. The claims are read again after the push: a
  change the claimant did not hold before whose locks overlap a claim taken
  meanwhile is dropped and refused, so two claimants of overlapping locks
  never both pass (`coding-loop/FR-10323`). `{:refused, [{change, refusal}]}` when one
  is held by another or conflicts, with no ref written; otherwise
  `{:ok, [{change, result}]}` in the order given. Options as `claim/4`.
  """
  @spec claim_all(Path.t(), [String.t()], String.t(), keyword()) ::
          {:ok | :refused,
           [{String.t(), :ok | {:taken, String.t()} | {:conflict, conflict()} | :error}]}
  def claim_all(root, changes, claimant, opts \\ []) do
    case IdClaims.remote(root) do
      nil ->
        {:ok, Enum.map(changes, &{&1, :ok})}

      remote ->
        locks =
          if l = opts[:locks], do: Map.new(changes, &{&1, l}), else: Locks.claims(root, changes)

        opts = Keyword.update(opts, :except, changes, &(&1 ++ changes))

        live = if Keyword.get(opts, :check, true), do: live(root, opts), else: []

        case precheck(live, changes, claimant, locks, opts) do
          [] ->
            taken = for c <- changes, do: {c, take(root, remote, c, claimant, locks[c], opts)}
            settle(root, taken, live, claimant, locks, opts)

          refusals ->
            {:refused, refusals}
        end
    end
  end

  # One read of the live claims checks every change. A change held by
  # another is refused here only in a batch: alone, its take answers the
  # same, under its own lapse.
  defp precheck(live, changes, claimant, locks, opts) do
    named? = opts[:named] == true

    for change <- changes,
        refusal = refusal(live, change, locks[change], claimant, named?, changes, opts),
        do: {change, refusal}
  end

  defp settle(root, taken, before, claimant, locks, opts) do
    named? = opts[:named] == true

    new =
      for {c, :ok} <- taken,
          Keyword.get(opts, :check, true),
          not Enum.any?(before, &(&1.change == c and owns?(&1.holder, claimant, named?))),
          do: c

    live = if new == [], do: [], else: live(root, opts)
    conflicts = for c <- new, {:conflict, _} = r <- [check(live, {c, locks[c]}, opts)], do: {c, r}

    if conflicts == [] do
      {:ok, taken}
    else
      release_all(root, new, claimant, false, opts)
      {:refused, conflicts}
    end
  end

  defp refusal(live, change, locks, claimant, named?, changes, opts) do
    with :ok <- check(live, {change, locks}, opts),
         %{holder: holder} <- length(changes) > 1 && Enum.find(live, &(&1.change == change)),
         false <- owns?(holder, claimant, named?) do
      {:taken, holder}
    else
      {:conflict, _} = conflict -> conflict
      _ -> nil
    end
  end

  defp take(root, remote, change, claimant, locks, opts) do
    named? = opts[:named] == true
    fields = fields(root, remote, claimant, named?, nil, opts[:head]) ++ [locks: locks]

    case IdClaims.claim(root, remote, change, claimant, @prefix, fields) do
      :taken -> held(root, remote, change, claimant, locks, opts)
      result -> result
    end
  end

  defp held(root, remote, change, claimant, locks, opts) do
    named? = opts[:named] == true

    case IdClaims.info(root, remote, change, @prefix) do
      nil ->
        :error

      info ->
        holder = holder(info)
        mine? = owns?(holder, claimant, named?)

        if mine? or lapse(info, merged_test(root, remote, [info]), []) do
          fields =
            fields(root, remote, claimant, named?, if(mine?, do: info), opts[:head]) ++
              [locks: locks]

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
  defp fields(root, remote, claimant, named?, held, commit) do
    checkout = if named?, do: [checkout: ""], else: []

    if String.starts_with?(claimant, "loop:") do
      checkout
    else
      base = (held && held[:base]) || remote_commit(root, remote, "refs/heads/main")

      head =
        commit ||
          if(named?,
            do: remote_commit(root, remote, "refs/heads/" <> claimant),
            else: Git.commit(root, "refs/heads/" <> claimant)
          )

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
          :ok | {:dropped | :taken | :frozen, String.t()} | :error
  def release(root, change, claimant, force? \\ false, opts \\ []) do
    {_, [{^change, result}]} = release_all(root, [change], claimant, force?, opts)
    result
  end

  @doc """
  Drops the claim on each of `changes` as `release/5` does, in one call
  (`coding-loop/FR-2255`): the claims are read first, and when another
  holds one and `force?` is not set, `{:refused, [{change, {:taken,
  holder}}]}` drops none; otherwise `{:ok, [{change, result}]}` in the
  order given, going on past a failed drop. A `freeze/` holder's claim is
  `{:frozen, holder}` and stays (`coding-loop/FR-345`).
  """
  @spec release_all(Path.t(), [String.t()], String.t(), boolean(), keyword()) ::
          {:ok | :refused,
           [
             {String.t(), :ok | {:dropped | :taken | :frozen, String.t()} | :error}
           ]}
  def release_all(root, changes, claimant, force? \\ false, opts \\ []) do
    named? = opts[:named] == true

    with remote when is_binary(remote) <- IdClaims.remote(root),
         {:ok, listed} <- IdClaims.list(root, remote, @prefix) do
      infos =
        for change <- changes,
            do: {change, if(change in listed, do: IdClaims.info(root, remote, change, @prefix))}

      case for {change, %{} = info} <- infos,
               not (force? or owns?(holder(info), claimant, named?)),
               do: {change, {:taken, holder(info)}} do
        [] -> {:ok, Enum.map(infos, &drop(root, remote, &1, listed))}
        refusals -> {:refused, refusals}
      end
    else
      nil -> {:ok, Enum.map(changes, &{&1, :ok})}
      _ -> {:ok, Enum.map(changes, &{&1, :error})}
    end
  end

  defp drop(root, remote, {change, info}, listed) do
    cond do
      change not in listed -> {change, :ok}
      info == nil -> {change, :error}
      String.starts_with?(info.branch, "freeze/") -> {change, {:frozen, holder(info)}}
      IdClaims.release(root, remote, change, @prefix) == :ok -> {change, {:dropped, holder(info)}}
      true -> {change, :error}
    end
  end

  @doc """
  Drops every claim whose holder branch is exactly `name`, on any host and
  whoever runs it (`coding-loop/FR-345`), a `freeze/` one included:
  `{:ok, [{change, :dropped | :error}]}`, or `:error` when the remote does
  not answer.
  """
  @spec release_holder(Path.t(), String.t()) :: {:ok, [{String.t(), :dropped | :error}]} | :error
  def release_holder(root, name) do
    case infos(root) do
      {:ok, remote, infos} ->
        {:ok,
         for {change, %{branch: ^name} = info} <- Enum.sort(infos) do
           case IdClaims.release(root, remote, change, @prefix, info.sha) do
             :ok -> {change, :dropped}
             _ -> {change, :error}
           end
         end}

      :error ->
        :error
    end
  end

  @doc """
  The tasks of `change` the loop runs, waits on or converged that `root`'s
  `tasks.md` leaves open (`coding-loop/FR-241`), one `CHANGE ID STATE`
  line each, for a lane's brief; one line saying so when the loop's store
  does not answer.
  """
  @spec loop_tasks(Path.t(), String.t()) :: [String.t()]
  def loop_tasks(root, change) do
    ticked =
      for %{box: :ticked, id: id} when is_binary(id) <-
            Tasks.parse(read_tasks(root, change)),
          do: id

    with :ok <- store() do
      Lagrange.Loop.Store.TaskRun
      |> Ash.Query.for_read(:loop_held, %{change: change, ticked: ticked})
      |> Ash.read!()
      |> Enum.map(&"#{change} #{&1.task} #{&1.state}")
    end
  rescue
    error -> ["#{change}: the loop's tasks were not read: " <> Exception.message(error)]
  end

  defp read_tasks(root, change) do
    case File.read(Path.join([root, "openspec/changes", change, "tasks.md"])) do
      {:ok, body} -> body
      _ -> nil
    end
  end

  defp store do
    repo = Lagrange.Loop.Repo

    if Process.whereis(repo) do
      :ok
    else
      {:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex, :ash])
      {:ok, :connected} = Lagrange.Loop.DbWait.connect(repo.config())
      {:ok, _} = Supervisor.start_link([{repo, pool_size: 1}], strategy: :one_for_one)
      :ok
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
        match?({:ok, _}, Git.run(root, ["check-ref-format", "--branch", name]))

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

      fn head -> main != nil and Carried.landed?(root, main, head, []) end
    else
      fn _head -> false end
    end
  end

  defp fetched_main(root, remote), do: IdClaims.fetched(root, remote, "refs/heads/main")

  defp remote_commit(root, remote, ref) do
    case Git.run(root, ["ls-remote", remote, ref], env: @no_prompt) do
      {:ok, out} ->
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
    not File.dir?(root) or is_nil(Git.commit(root, "refs/heads/" <> branch))
  end

  defp gone?(_info), do: false

  defp running?(pid) when is_binary(pid) do
    not String.match?(pid, ~r/\A\d+\z/) or
      match?(
        {_, 0},
        Lagrange.Loop.Spawn.cmd("ps", ["-p", pid], stderr_to_stdout: true, deadline: 10_000)
      )
  end

  defp running?(nil), do: true

  defp host,
    do: Lagrange.Loop.Spawn.cmd("hostname", [], deadline: 10_000) |> elem(0) |> String.trim()
end
