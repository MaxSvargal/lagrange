defmodule Lagrange.Loop.Preflight do
  @moduledoc """
  The checks before a change's first coder turn (`coding-loop/FR-021`):
  each change validates strictly in an extract of the `openspec/` tree of
  the ref it starts from (`ref/2`) and the in-tree targets of its symlinks, never in the
  checkout (`coding-loop/FR-315`), but not one its own branch archived
  (`coding-loop/FR-12299`), the base ref exists, the tools the
  settings name are on `PATH`, the coder's environment holds no variable
  `forbidden_env` matches (named, never its value), the loop's database
  answers, the checkout provides
  `lagrange-lane-protocol` (`coding-loop/FR-144`; a platform skill it keeps
  that differs from the pinned copy only warns, `coding-loop/FR-12440`), and
  no hand-back branch that
  can land carries a change (`coding-loop/FR-10011`,
  `coding-loop/FR-10159`; `start.carry` is `Gatehouse.OpenSpec.Carried.loop_start/2`
  when the runner read it already). It
  runs no finish gate and refuses nothing over the state of the base
  (`coding-loop/FR-032`). Each failed check is one reason. The extract in
  the host's temp dir carries the OS process id, so loops on one host
  never share it.

  With `start.sign_ins` (`sign_ins/3`), the agent CLI is signed in for at
  least one account of the pool, or cannot tell for one; when every account
  answers signed out, each is one reason naming its dir and its login
  command (`coding-loop/FR-471`).

  `machine/2` is the part that needs no change, which `mix lagrange.loop
  doctor` prints (`coding-loop/FR-148`); with every account signed out, a
  change holding tasks that need the CLI (`Gatehouse.OpenSpec.PersonQueue.machine/2`)
  is one more reason naming them.

  Options replace a check for a test: `:validate` (`fn dir, change ->
  :ok | {:error, text} end`, `dir` the extract) and `:database`
  (`fn -> :ok | {:error, text} end`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{AccountState, Blocked, Config, Git, Rehearsal, Skills, Tasks}
  alias Lagrange.Loop.Agent.Cli

  @rehearsal_ms 1_000
  @sign_in_ms 10_000
  @reading {__MODULE__, :reading}

  @doc "The reasons to refuse the start, empty when it may go on."
  @spec run(map(), keyword()) :: [String.t()]
  def run(start, opts \\ []) do
    validate = Keyword.get(opts, :validate, &validate/2)
    {sign_in, machine} = List.keytake(machine(start, opts), "sign-in", 0)

    List.flatten([
      for(
        {ref, changes} <- Enum.group_by(start.changes, &ref(start, &1)),
        Git.commit(start.root, ref) != nil,
        do:
          extracted(
            start.root,
            ref,
            &Enum.flat_map(changes, fn c ->
              if archived_there?(start, c), do: [], else: error(validate.(&1, c))
            end)
          )
      ),
      for({_, {:error, reasons}} <- machine, do: reasons),
      carried(start),
      signed_out(start[:sign_ins] || []),
      needs_cli(start, sign_in),
      providers(start, opts),
      placement(start)
    ])
  end

  # `coding-loop/FR-12299`: a branch that archived its change has only its landing left.
  defp archived_there?(start, change) do
    ref = Map.get(start[:from] || %{}, change)

    ref != nil and Git.tree(start.root, ref, change) == nil and
      Blocked.archived?(start.root, ref, change)
  end

  @doc "The ref `change` validates at: its branch in `start.from`, else `start.base`."
  @spec ref(map(), String.t()) :: String.t()
  def ref(start, change), do: Map.get(start[:from] || %{}, change) || start.base

  @doc """
  The data a refused start records beside its reasons: `"base"`, the commit
  of `start.base`, and `"items"`, each change `reasons` fail validating with
  the commit it was validated at.
  """
  @spec evidence(map(), [String.t()]) :: map()
  def evidence(start, reasons) do
    %{
      "base" => Git.commit(start.root, start.base),
      "items" =>
        for(
          c <- start.changes,
          Enum.any?(reasons, &String.starts_with?(&1, c <> " fails openspec validate")),
          do: %{"change" => c, "base" => Git.commit(start.root, ref(start, c))}
        )
    }
  end

  @doc """
  The start checks that need no change (`coding-loop/FR-148`), in order, each
  `{name, :ok | :unknown | {:warning | :error, reasons}}`: the base ref, the tools, the
  coder's environment, the loop's database, the lane protocol and the agent
  CLI's sign-in from `start.sign_ins`, `:unknown` when no account can tell. A warning
  refuses no run.
  """
  @spec machine(map(), keyword()) :: [
          {String.t(), :ok | :unknown | {:warning | :error, [String.t()]}}
        ]
  def machine(start, opts \\ []) do
    database = Keyword.get(opts, :database, &database/0)

    [
      {"base",
       if(Git.commit(start.root, start.base) != nil,
         do: [],
         else: ["the base ref #{start.base} is missing"]
       )},
      {"tools",
       for(
         tool <- start.config[:tools] || [],
         !System.find_executable(to_string(tool)),
         do: "the tool #{tool} loop: [tools:] names is not on PATH"
       )},
      {"environment", forbidden(start.env, start.config[:forbidden_env] || [])},
      {"database", error(database.())},
      {"protocol", protocol(start.root, Config.config_dir(start.config))}
    ]
    |> Enum.map(fn
      {name, {:warning, _} = warning} -> {name, warning}
      {name, []} -> {name, :ok}
      {name, reasons} -> {name, {:error, reasons}}
    end)
    |> Kernel.++([{"sign-in", sign_in_state(start[:sign_ins] || [])}])
    |> Kernel.++(copies(start))
  end

  # coding-loop/FR-10238: a full copy under the loop root warns and refuses nothing.
  defp copies(%{copy_root: root, env: env}) do
    cp = :os.find_executable(~c"cp", String.to_charlist(env["PATH"] || ""))

    case Gatehouse.Clone.full_copy(root, cp: cp && to_string(cp)) do
      nil -> [{"copies", :ok}]
      finding -> [{"copies", {:warning, [finding]}}]
    end
  end

  defp copies(_start), do: []

  defp sign_in_state(sign_ins) do
    cond do
      Enum.any?(sign_ins, &(&1.status == :ok)) -> :ok
      (reasons = signed_out(sign_ins)) != [] -> {:error, reasons}
      true -> :unknown
    end
  end

  # coding-loop/FR-148: a signed-out CLI names the changes' tasks that need it.
  defp needs_cli(start, {"sign-in", {:error, _}}) do
    for change <- start.changes,
        ids = Gatehouse.OpenSpec.PersonQueue.machine(start.root, change),
        ids != [],
        do:
          "#{change} holds tasks that need the signed-in agent CLI (#{Enum.join(ids, ", ")}), " <>
            "and the agent CLI is signed out; sign in, then `mix lagrange.loop doctor`"
  end

  defp needs_cli(_start, _sign_in), do: []

  # coding-loop/FR-10158, FR-10159: only a hand-back that can land refuses.
  defp carried(%{carry: %{refusals: refusals}}), do: refusals

  defp carried(start),
    do: Gatehouse.OpenSpec.Carried.loop_start(start.root, start.changes).refusals

  @doc """
  The sign-in of each account of `pool` (`Lagrange.Loop.Accounts.pool/2`):
  `agent`'s `auth_status/1` with `agent_opts` and the account's environment,
  in order, as maps of `:account`, `:dir`, `:login` and `:status` (`:ok`,
  `{:error, reason}` or `:unknown`). An agent without the callback and a
  check that has not answered in ten seconds are `:unknown`
  (`coding-loop/FR-471`); an account whose turns run as another Unix user is
  checked as that user, with `:as` (`coding-loop/FR-1893`).

  An account directory with no sign-in is `{:no_sign_in, why}` and asks the
  agent nothing; a signed-in or unknown account whose usage limit is spent
  is `{:quota, reason, until}` (`coding-loop/FR-1657`).
  """
  @spec sign_ins(module(), keyword(), [map()]) :: [map()]
  def sign_ins(agent, agent_opts, pool) do
    checks? =
      match?({:module, _}, Code.ensure_loaded(agent)) and
        function_exported?(agent, :auth_status, 1)

    pool
    |> Task.async_stream(
      fn account ->
        case AccountState.sign_in(account) do
          {:no_sign_in, _} = state -> state
          _ -> auth(account, checks?, agent, agent_opts)
        end
      end,
      timeout: @sign_in_ms,
      on_timeout: :kill_task,
      ordered: true
    )
    |> Enum.zip_with(pool, fn answer, account ->
      status =
        case answer do
          {:ok, {:no_sign_in, why}} -> kept(account, {:no_sign_in, why})
          {:ok, {:error, reason}} -> {:error, reason}
          {:ok, :ok} -> spent(account, :ok)
          _ -> spent(account, :unknown)
        end

      %{account: account.name, dir: account.dir, login: account.login, status: status}
    end)
  end

  defp kept(account, state) do
    AccountState.record(account, state)
    state
  end

  defp auth(_account, false, _agent, _opts), do: :unknown

  # coding-loop/FR-1893: a user account is checked as that user, the path its turns take.
  defp auth(%{user: user} = account, true, agent, opts) when is_binary(user),
    do: agent.auth_status(Keyword.merge(opts, env: account.env, as: user))

  defp auth(account, true, agent, opts),
    do: agent.auth_status(Keyword.put(opts, :env, account.env))

  defp spent(account, status) do
    case AccountState.quota(account.dir) do
      {reason, until} -> {:quota, reason, until}
      nil -> status
    end
  end

  defp signed_out(sign_ins) do
    if sign_ins != [] and Enum.all?(sign_ins, &(elem_kind(&1.status) in [:error, :no_sign_in])),
      do: Enum.map(sign_ins, &not_signed_in/1),
      else: []
  end

  defp elem_kind(status) when is_tuple(status), do: elem(status, 0)
  defp elem_kind(status), do: status

  defp not_signed_in(%{dir: dir, login: login, status: {:no_sign_in, why}}),
    do:
      "the agent CLI account #{dir} has no sign-in (#{why}); sign it in as the loop's user with `#{login}`"

  defp not_signed_in(%{dir: dir, login: login, status: {:error, reason}}) do
    status = if reason == Cli.not_signed_in(), do: "loggedIn: false", else: reason

    if Cli.no_egress?(reason),
      do: "the account #{dir} reaches no API in its turn's environment (#{reason})",
      else:
        "the agent CLI is not signed in for #{dir} (#{status}); sign in as the loop's user with `#{login}`"
  end

  @doc """
  The start's warnings, which refuse nothing (`coding-loop/FR-10183`): a critical
  change whose `finish: [critical:]` names no `mix gatehouse.mutate`.
  """
  @spec warnings(map()) :: [{String.t(), String.t()}]
  def warnings(start) do
    mutate? =
      Enum.any?(List.wrap((start.config[:finish] || [])[:critical]), &(&1 =~ "gatehouse.mutate"))

    for change <- start.changes,
        !mutate?,
        Tasks.radius(start.root, change) == :critical,
        do:
          {change,
           "#{change} is critical and finish: [critical:] names no mix gatehouse.mutate command, so its tests are never checked against mutants"}
  end

  defp error(:ok), do: []
  defp error({:error, text}), do: [text]

  defp protocol(root, config_dir) do
    case Skills.find(root, "lagrange-lane-protocol", config_dir: config_dir) do
      {:ok, _} ->
        # coding-loop/FR-12440: an old text is no reason to stop a product's development.
        old =
          for name <- Skills.drifted(root) do
            "`.claude/skills/#{name}` differs from the pinned copy under #{Path.relative_to(Skills.platform(root), root)}: " <>
              "refresh it with `mix gatehouse.openspec.skills` and commit, or `git rm -r .claude/skills/#{name}` so the loop links the pinned copy"
          end

        if old == [], do: [], else: {:warning, old}

      :error ->
        [
          "no skill `lagrange-lane-protocol` under .claude/skills/ or in a plugin the project " <>
            "settings enable; every session follows it"
        ]
    end
  end

  defp extracted(root, ref, fun) do
    dir =
      Gatehouse.TempPath.path("loop-preflight-#{:erlang.phash2(root)}")

    File.mkdir_p!(dir)
    tar = dir <> ".tar"

    try do
      case Git.run(root, ["archive", "--format=tar", "-o", tar, ref | archive_paths(root, ref)]) do
        {:ok, _} -> :ok = :erl_tar.extract(String.to_charlist(tar), cwd: String.to_charlist(dir))
        {:error, _} -> :ok
      end

      shipped_schemas(dir)
      fun.(dir)
    after
      File.rm_rf!(dir)
      File.rm(tar)
    end
  end

  # A product whose `openspec/schemas` is an untracked link to the shipped schemas
  # (`gatehouse.openspec.schemas`) gets the same link in the extract (`coding-loop/FR-1951`).
  defp shipped_schemas(dir) do
    schemas = Path.join(dir, "openspec/schemas")

    if File.dir?(Path.join(dir, "openspec")) and not match?({:ok, _}, File.lstat(schemas)),
      do: File.ln_s!(Gatehouse.OpenSpec.Schemas.dir(), schemas)
  end

  # The pathspecs of the extract: `openspec/` itself, the in-repository
  # target of every symlink under it (`coding-loop/FR-386`), and an exclusion
  # for each link that leaves the repository, which is never followed.
  defp archive_paths(root, ref), do: links(root, ref, ["openspec"], ["openspec"], [], 0)

  @link_rounds 8

  defp links(root, ref, scan, paths, excluded, round) do
    if scan == [] or round >= @link_rounds do
      paths ++ Enum.map(Enum.uniq(excluded), &(":(exclude)" <> &1))
    else
      found = for path <- scan, entry <- link_entries(root, ref, path), do: entry

      {inside, outside} =
        Enum.reduce(found, {[], []}, fn {link, target}, {inside, outside} ->
          case resolve(link, target) do
            {:ok, dest} ->
              if exists?(root, ref, dest), do: {[dest | inside], outside}, else: {inside, outside}

            :outside ->
              {inside, [link | outside]}
          end
        end)

      new = inside |> Enum.uniq() |> Enum.reject(&(&1 in paths))
      links(root, ref, new, paths ++ new, excluded ++ outside, round + 1)
    end
  end

  # Mode 120000 entries under `path` at `ref`: `{link path, target}`.
  defp link_entries(root, ref, path) do
    case Git.run(root, ["ls-tree", "-r", "-z", ref, "--", path]) do
      {:ok, out} ->
        for line <- String.split(out, <<0>>, trim: true),
            [meta, link] <- [String.split(line, "\t", parts: 2)],
            ["120000", "blob", sha] <- [String.split(meta, " ")],
            {:ok, target} <- [Git.run(root, ["cat-file", "blob", sha])],
            do: {link, target}

      {:error, _} ->
        []
    end
  end

  defp exists?(root, ref, path),
    do: match?({:ok, out} when out != "", Git.run(root, ["ls-tree", ref, "--", path]))

  # The repository path a link at `link` with `target` names, or `:outside`
  # when the target is absolute or climbs above the repository root.
  defp resolve(link, target) do
    if String.starts_with?(target, "/") do
      :outside
    else
      (Path.split(Path.dirname(link)) ++ Path.split(target))
      |> Enum.reduce_while([], fn
        ".", acc -> {:cont, acc}
        "..", [] -> {:halt, :outside}
        "..", [_ | rest] -> {:cont, rest}
        seg, acc -> {:cont, [seg | acc]}
      end)
      |> case do
        [_ | _] = acc -> {:ok, acc |> Enum.reverse() |> Path.join()}
        _ -> :outside
      end
    end
  end

  # The first finding rides on the first line, so a one-line log shows it.
  defp refusal(change, out) do
    lines = out |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
    [first | rest] = if lines == [], do: ["no output"], else: lines
    Enum.join(["#{change} fails openspec validate --strict: #{first}" | rest], "\n")
  end

  defp validate(root, change) do
    case System.find_executable("openspec") do
      nil ->
        {:error, "openspec is not on PATH, so #{change} cannot be validated"}

      exe ->
        case Lagrange.Loop.Spawn.cmd(exe, ["validate", change, "--strict"],
               deadline: 300_000,
               cd: root,
               stderr_to_stdout: true
             ) do
          {_, 0} -> :ok
          {out, _} -> {:error, refusal(change, out)}
        end
    end
  end

  @doc """
  The reasons a local rehearsal cannot start on this machine
  (`coding-loop/FR-474`), empty when it may go on: `agent`'s
  `auth_status/1` with `agent_opts`, and the columns the loop's resources
  need that the loop's database lacks once the pending migrations of
  `migrations` (default the checkout's) are applied, as the rehearsal
  sandbox applies them (`Lagrange.Loop.Rehearsal.migrate/1`). Both run side
  by side for at most one second; a check that has not answered by then, or
  a sign-in the agent cannot tell, is no reason.
  """
  @spec rehearsal(module(), keyword(), Path.t()) :: [String.t()]
  def rehearsal(agent, agent_opts, migrations \\ Rehearsal.migrations()) do
    [Task.async(fn -> sign_in(agent, agent_opts) end), Task.async(fn -> schema(migrations) end)]
    |> Task.yield_many(@rehearsal_ms)
    |> Enum.flat_map(fn
      {_task, {:ok, reasons}} ->
        reasons

      {task, _} ->
        Task.shutdown(task, :brutal_kill)
        []
    end)
  end

  defp sign_in(agent, agent_opts) do
    with {:module, _} <- Code.ensure_loaded(agent),
         true <- function_exported?(agent, :auth_status, 1),
         {:error, reason} <- agent.auth_status(agent_opts) do
      [reason]
    else
      _ -> []
    end
  end

  # One read of each of the loop's resources, in a rehearsal sandbox holding the checkout's
  # pending migrations: a column a resource needs and the database lacks, even after them,
  # fails its read. The first failure is the reason, as a failed statement leaves the reads
  # after it nothing to tell. A read that fails inside the sandbox rolls it back and raises,
  # so the resource being read is kept in the process dictionary for the reason. A migration
  # waits for a lock at most half the check's second, so a table the live loop holds is a
  # reason before the check is cut off.
  defp schema(migrations) do
    Rehearsal.sandbox(fn ->
      case Rehearsal.migrate(migrations, lock_timeout_ms: div(@rehearsal_ms, 2)) do
        :ok -> reads()
        {:error, reason} -> [reason]
      end
    end)
  rescue
    e ->
      case Process.delete(@reading) do
        nil -> ["the loop's database is unreachable: #{Exception.message(e)}"]
        resource -> [unmigrated(resource, Exception.message(e))]
      end
  catch
    :exit, reason -> ["the loop's database is unreachable: #{inspect(reason)}"]
  end

  defp reads do
    Lagrange.Loop.Store
    |> Ash.Domain.Info.resources()
    |> Enum.filter(&(Ash.DataLayer.data_layer(&1) == AshPostgres.DataLayer))
    |> Enum.reduce_while([], fn resource, [] ->
      Process.put(@reading, resource)

      case resource |> Ash.Query.limit(1) |> Ash.read() do
        {:ok, _} -> {:cont, []}
        {:error, e} -> {:halt, [unmigrated(resource, Exception.message(e))]}
      end
    end)
    |> tap(fn _ -> Process.delete(@reading) end)
  end

  defp unmigrated(resource, message) do
    "the loop's database cannot read #{AshPostgres.DataLayer.Info.table(resource)} " <>
      "(#{cause(message)}): is it migrated?"
  end

  # The line of an Ash error that names its cause (`* ** (Postgrex.Error) ...`),
  # without the breadcrumbs, the query and the stack around it.
  defp cause(message) do
    lines = message |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
    found = Enum.find(lines, &String.starts_with?(&1, "* "))
    if found, do: String.trim_leading(found, "* "), else: List.last(lines, "no message")
  end

  defp database do
    case Lagrange.Loop.Store.Loop |> Ash.Query.limit(1) |> Ash.read() do
      {:ok, _} -> :ok
      {:error, e} -> {:error, "the loop's database is unreachable: #{Exception.message(e)}"}
    end
  rescue
    e -> {:error, "the loop's database is unreachable: #{Exception.message(e)}"}
  catch
    :exit, reason -> {:error, "the loop's database is unreachable: #{inspect(reason)}"}
  end

  @doc "The variables of `env` a `forbidden_env` pattern (`*` matches any run) matches, one reason each."
  @spec forbidden(map(), [String.t()]) :: [String.t()]
  def forbidden(env, patterns) do
    for {name, _value} <- Enum.sort(env),
        pattern <- patterns,
        matches?(name, pattern),
        uniq: true,
        do:
          "the environment holds #{name}, which forbidden_env #{inspect(pattern)} forbids in the coder's environment"
  end

  # coding-loop/FR-184: with declared providers the loop checks each at
  # configuration and starts while one serves; otherwise one reason per
  # provider. `opts[:providers]` replaces the host checks for a test.
  defp providers(%{profile: %{providers: [_ | _] = declared} = profile} = start, opts) do
    declared
    |> Lagrange.Loop.Providers.configure(
      Keyword.merge(
        [
          tenant: Lagrange.Loop.Providers.tenant(profile),
          settings: Path.join([start.root, ".claude", "settings.json"])
        ],
        Keyword.get(opts, :providers, [])
      )
    )
    |> Lagrange.Loop.Providers.refusals()
  end

  defp providers(_start, _opts), do: []

  # coding-loop/FR-188/S5: a placement naming a provider the profile does not
  # declare, or a kind that is none, refuses the start naming it.
  defp placement(%{config: config} = start) when is_list(config) do
    names = for p <- Lagrange.Loop.Providers.all(start[:profile], config), do: p.name

    for unknown <-
          Lagrange.Loop.Pick.unknown(config[:placement], names, Lagrange.Loop.Providers.kinds()),
        do:
          "loop: [placement:] names `#{unknown}`, which the host profile declares as no provider or kind"
  end

  defp placement(_start), do: []

  defp matches?(name, pattern) do
    regex = "^" <> (pattern |> String.split("*") |> Enum.map_join(".*", &Regex.escape/1)) <> "$"
    Regex.match?(Regex.compile!(regex), name)
  end
end
