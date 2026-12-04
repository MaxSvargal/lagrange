defmodule Lagrange.ModelAccess.Cli.Launch do
  @moduledoc """
  How a delegated invocation is started, confined, and stopped.

  The half of the backend that talks to the operating system: the muontrap
  wrapper, the confinement profile, the agent's home directory, cgroups and
  termination. Guarantees this host cannot keep are reported by
  `unmet_guarantees/0`.

  The child's stdin is a FIFO made by `Lagrange.ModelAccess.Cli.Input` and opened
  by the launch shell, because muontrap holds the wrapper's own stdin.
  """
  @moduledoc tier: :internal

  alias Lagrange.ModelAccess.Backend
  alias Lagrange.ModelAccess.Cli.Env

  @config_module Lagrange.ModelAccess.Backend.DelegatedCli

  # ⚠️ Compile-time on purpose: a production build has no runtime path or
  # environment variable that widens the profile. Defaults to `[]`.
  @permit_extra_subpath_templates Application.compile_env(
                                    :lagrange_model_access,
                                    [@config_module, :permit_extra_subpaths],
                                    []
                                  )

  @uid_placeholder "{uid}"

  @toolchain_candidates ["/var/db/xcode_select_link", "/Library/Developer/CommandLineTools"]

  # ⚠️ The child's stdin, redirected before the confinement wrapper runs. The argv
  # travels as positional parameters, so nothing in it is read as shell syntax,
  # and `exec` adds no process level, so reaping is untouched.
  @stdin_detach_script ~S(exec "$@" </dev/null)

  @stdin_prompt_script ~S(exec <"$1"; rm -f -- "$1"; shift; exec "$@")

  @doc """
  The wrapper's own executable. The CLI is always launched under it, which is
  what makes descendant reaping possible.
  """
  @spec wrapper_path() :: String.t()
  def wrapper_path, do: MuonTrap.Port.muontrap_path()

  @doc """
  Builds the `Port.open/2` options for launching `command` under the wrapper.

  `:storage_path` is required. Notable defaults:

    * `log_output:` is not dead config: without it muontrap does not pass
      `--capture-output`, and the run "succeeds" with zero bytes captured.
    * The parent-session env scrub is applied here so no call site can forget
      it; an inherited `CLAUDECODE` makes the CLI refuse to launch.
    * `:cd` defaults to `:workspace_path`, else the storage path. A confined
      CLI whose cwd is outside the permit exits 1 with no output, and an empty
      directory makes the agent search instead of work. The workspace is added
      to the permit, not swapped in, so `HOME` stays inside it.

  The child's stdin (never the port's, which muontrap uses for acks and
  orphan detection) is redirected by `/bin/sh` before confinement applies:

    * no input: `/dev/null`, else the CLI waits out a 3 s stdin timeout
    * `:prompt`: a `0600` file under the storage path, unlinked once opened;
      argv would hit the per-argument `E2BIG` limit for large prompts
    * `:input`: a FIFO from `Lagrange.ModelAccess.Cli.Input`, the live channel
      `Lagrange.ModelAccess.Cli.Stream` launches every child with

  `:home_files` is `{relative_path, content}` pairs written (`0600`) into the
  agent home after it is emptied.
  """
  @spec port_options(String.t(), [String.t()], keyword()) :: keyword()
  def port_options(command, args, opts \\ []) do
    storage_path = require_storage_path!(opts)
    workspace_path = Keyword.get(opts, :workspace_path)
    home = prepare_agent_home!(storage_path, workspace_path || storage_path)
    write_home_files!(home, Keyword.get(opts, :home_files, []))
    if Keyword.get(opts, :egress), do: sweep_bridge_dirs(System.tmp_dir())

    {command, args} =
      confine(command, args, storage_path, workspace_path, Keyword.get(opts, :egress))

    # ⚠️ Anywhere in the argv: a narrowed egress wraps `bwrap` in a bridge shell.
    bubblewrap? = Enum.any?([command | args], &(Path.basename(&1) == "bwrap"))
    {command, args} = redirect_stdin(command, args, storage_path, stdin_source(opts))

    opts
    |> Keyword.delete(:storage_path)
    |> Keyword.delete(:workspace_path)
    |> Keyword.delete(:prompt)
    |> Keyword.delete(:input)
    |> Keyword.delete(:egress)
    |> Keyword.delete(:home_files)
    |> Keyword.put_new(:cd, workspace_path || storage_path)
    |> put_cgroup_base()
    |> put_env(home, bubblewrap?)
    |> Keyword.put_new(:log_output, :debug)
    |> Keyword.put_new(:stderr_to_stdout, true)
    |> then(&MuonTrap.Options.validate(:daemon, command, args, &1))
    |> MuonTrap.Port.port_options()
    |> Kernel.++([:stream])
  end

  @doc """
  The per-tenant home the confined CLI is given, inside its own permit path.

  The operator's `$HOME` holds the CLI's credentials, every past session and
  hook definitions that run shell commands, so the child gets a `HOME` inside
  the path it is already confined to and nothing under the operator's.

  Nothing needs seeding: the CLI creates its own config on first use. The home
  is reset on every launch (apart from session transcripts, see
  `prepare_agent_home!/2`), so no file a child writes, such as a `hooks`
  entry, configures a later run for the same tenant. The cost is a cold start.

  One home per storage path means one launch at a time per storage path: a
  second launch empties the home the first is running from. Concurrent runs
  for one tenant need separate storage paths.
  """
  @spec agent_home(String.t()) :: String.t()
  def agent_home(storage_path) when is_binary(storage_path) do
    Path.join(storage_path, ".agent-home")
  end

  @doc """
  Creates the per-tenant home empty, discarding whatever a previous launch left
  apart from the CLI's own session transcripts.

  Returns the path. See `agent_home/1` for why it is emptied rather than reused.

  Session transcripts (`*.jsonl` directly under `projects/<slug>/`) survive
  the wipe, because they are the conversation `--resume` reopens. They are the
  child's own words, not configuration; everything else is discarded.

  An empty `projects/<slug>/memory/MEMORY.md` is seeded, so the CLI's
  first-turn memory read succeeds. We write it from a constant, so it
  configures nothing.
  """
  @spec prepare_agent_home!(String.t(), String.t() | nil) :: String.t()
  def prepare_agent_home!(storage_path, child_cwd \\ nil) when is_binary(storage_path) do
    home = agent_home(storage_path)
    stash = stash_transcripts!(home, storage_path)
    File.rm_rf!(home)
    File.mkdir_p!(Path.join(home, ".claude"))
    File.mkdir_p!(Path.join(home, "tmp"))
    seed_memory!(home, child_cwd || storage_path)
    restore_transcripts!(home, stash)
    home
  end

  defp stash_transcripts!(home, storage_path) do
    stash = Path.join(storage_path, ".agent-home-transcripts")
    File.rm_rf!(stash)

    case File.rename(Path.join([home, ".claude", "projects"]), stash) do
      :ok -> stash
      {:error, _no_projects_directory} -> nil
    end
  end

  # ⚠️ Puts back only the `*.jsonl` transcripts, after `seed_memory!/2`, so the
  # seeded `MEMORY.md` stays empty.
  defp restore_transcripts!(_home, nil), do: :ok

  defp restore_transcripts!(home, stash) do
    stash
    |> Path.join("*/*.jsonl")
    |> Path.wildcard()
    |> Enum.each(fn transcript ->
      slug = Path.basename(Path.dirname(transcript))
      directory = Path.join([home, ".claude", "projects", slug])

      File.mkdir_p!(directory)
      File.rename!(transcript, Path.join(directory, Path.basename(transcript)))
    end)

    File.rm_rf!(stash)
    :ok
  end

  # ⚠️ The CLI's project slug of the child's `:cd`, never the BEAM's cwd: non-alphanumerics
  # become dashes; past 200 it is cut and suffixed with the base-36 of the path's string hash.
  defp seed_memory!(home, cwd) do
    memory = Path.join([home, ".claude", "projects", project_slug(cwd), "memory"])

    File.mkdir_p!(memory)
    File.write!(Path.join(memory, "MEMORY.md"), "")
  end

  @slug_limit 200

  defp project_slug(cwd) do
    units =
      for <<unit::16 <- :unicode.characters_to_binary(cwd, :utf8, {:utf16, :big})>>, do: unit

    slug = for unit <- units, into: "", do: if(alnum?(unit), do: <<unit>>, else: "-")

    if byte_size(slug) <= @slug_limit,
      do: slug,
      else: binary_part(slug, 0, @slug_limit) <> "-" <> string_hash(units)
  end

  defp alnum?(unit), do: unit in ?a..?z or unit in ?A..?Z or unit in ?0..?9

  defp string_hash(units) do
    units
    |> Enum.reduce(0, fn unit, hash ->
      <<signed::signed-32>> = <<hash * 31 + unit::32>>
      signed
    end)
    |> abs()
    |> Integer.to_string(36)
    |> String.downcase()
  end

  # ⚠️ `:storage_path` is required and its absence raises: without it the launch
  # would be unconfined, silently.
  defp require_storage_path!(opts) do
    storage_path = Keyword.get(opts, :storage_path)

    if not is_binary(storage_path) do
      raise ArgumentError, """
      `:storage_path` is required to launch the delegated CLI.

      The CLI is a control-plane process that reads and writes tenant storage
      with ordinary filesystem calls (015 research R16). Without a path to
      confine it to, it reaches every other tenant's storage -- they are
      siblings under one root -- and the platform's own files above them.

      This raises rather than launching unconfined because confinement that
      depends on the caller remembering an option is indistinguishable from no
      confinement at every call site that forgets (005 R9b).
      """
    end

    storage_path
  end

  @doc """
  The directories this build lets a confined CLI reach outside its own
  storage, from the compile-time templates.

  `[]` on every build, with no runtime setting that changes it. The CLI's
  scratch base is relocated into the per-tenant home through
  `CLAUDE_CODE_TMPDIR` (set by `Cli.Env`) rather than granted: a grant would
  expose every Claude Code scratchpad of that uid on the host.

  `{uid}` in a template is the owner of `permit_path`, derived rather than
  hard-coded. `ExSandbox.Hardening.Confinement` stays generic and sees only an
  opaque list of paths.
  """
  @spec permit_extra_subpaths(String.t()) :: [String.t()]
  def permit_extra_subpaths(permit_path) when is_binary(permit_path) do
    expand_permit_subpaths(@permit_extra_subpath_templates, permit_path)
  end

  @doc """
  Substitutes `#{@uid_placeholder}` in each template with the owner of
  `permit_path`.

  Separate from `permit_extra_subpaths/1` so the substitution can be driven
  with any template list, independent of the build's.
  """
  @spec expand_permit_subpaths([String.t()], String.t()) :: [String.t()]
  def expand_permit_subpaths([], _permit_path), do: []

  def expand_permit_subpaths(templates, permit_path)
      when is_list(templates) and is_binary(permit_path) do
    uid = permit_path |> File.stat!() |> Map.fetch!(:uid) |> Integer.to_string()
    Enum.map(templates, &String.replace(&1, @uid_placeholder, uid))
  end

  @doc """
  The directories this platform will look in for a host toolchain, in order.

  First the host's active-developer-directory link (what `xcode-select -p`
  prints, read without spawning it), then the standalone command-line tools.
  Neither is trusted: `host_toolchain/2` resolves and checks both. On Linux
  neither exists and nothing is granted.
  """
  @spec toolchain_candidates() :: [String.t()]
  def toolchain_candidates, do: @toolchain_candidates

  @doc """
  The host toolchain a confined child may be given, or why it may not have one.

  Returns `{:ok, dir}` for the narrowest directory that carries the tools,
  `{:error, {:writable, dir}}` when the only one offered could be rewritten by
  the run's identity (a host to fix), and `{:error, :no_toolchain}` when none
  is offered (most hosts).

  A candidate is resolved to its real path, then kept only if its `usr/bin`
  holds regular files (a shape check, not `:os.type()`) and it is owned by
  another identity with no group or other write bit. The grant is read and
  write, so a writable toolchain would let a run replace `git` for every later
  run and the operator's shell; it is refused.
  """
  @spec host_toolchain(String.t(), [String.t()]) ::
          {:ok, String.t()} | {:error, :no_toolchain | {:writable, String.t()}}
  def host_toolchain(permit_path, candidates \\ @toolchain_candidates)
      when is_binary(permit_path) and is_list(candidates) do
    case run_uid(permit_path) do
      {:ok, uid} -> choose_toolchain(candidates, uid)
      :error -> {:error, :no_toolchain}
    end
  end

  @doc """
  The same answer without a permit path, for `unmet_guarantees/0`.

  The identity is the owner of this VM user's home, which is who creates every
  permit path. If it cannot be read, reports no toolchain.
  """
  @spec host_toolchain() :: {:ok, String.t()} | {:error, :no_toolchain | {:writable, String.t()}}
  def host_toolchain do
    case System.user_home() do
      home when is_binary(home) -> host_toolchain(home)
      _ -> {:error, :no_toolchain}
    end
  end

  @doc """
  The toolchain grant `confinement_opts/3` appends: `[]` or the toolchain
  directory itself, never a parent.
  """
  @spec toolchain_grants(String.t(), [String.t()]) :: [String.t()]
  def toolchain_grants(permit_path, candidates \\ @toolchain_candidates) do
    case host_toolchain(permit_path, candidates) do
      {:ok, dir} -> [dir]
      {:error, _reason} -> []
    end
  end

  defp run_uid(path) do
    case File.stat(path) do
      {:ok, %File.Stat{uid: uid}} -> {:ok, uid}
      {:error, _reason} -> :error
    end
  end

  defp choose_toolchain(candidates, uid) do
    usable =
      candidates
      |> Enum.map(&real_path/1)
      |> Enum.filter(&carries_toolchain?/1)

    case Enum.find(usable, &owned_by_another?(&1, uid)) do
      nil -> refusal(usable)
      dir -> {:ok, dir}
    end
  end

  defp refusal([refused | _rest]), do: {:error, {:writable, refused}}
  defp refusal([]), do: {:error, :no_toolchain}

  # ⚠️ `resolve_executable/1` does not re-resolve a link's absolute target, so a
  # link into `/var` or `/tmp` stays unresolved after one pass.
  defp real_path(path, hops \\ 32)
  defp real_path(path, 0), do: path

  defp real_path(path, hops) do
    case path |> Path.expand() |> ExSandbox.Hardening.Confinement.resolve_executable() do
      ^path -> path
      resolved -> real_path(resolved, hops - 1)
    end
  end

  defp carries_toolchain?(dir) do
    bin = Path.join(dir, "usr/bin")

    case File.ls(bin) do
      {:ok, entries} -> Enum.any?(entries, &File.regular?(Path.join(bin, &1)))
      {:error, _reason} -> false
    end
  end

  defp owned_by_another?(dir, uid) do
    case File.stat(dir) do
      {:ok, %File.Stat{uid: owner, mode: mode}} ->
        owner != uid and Bitwise.band(mode, 0o022) == 0

      {:error, _reason} ->
        false
    end
  end

  @typedoc "A launch the host confines: the wrapper, its arguments, the working directory and the environment."
  @type confined :: %{
          cmd: String.t(),
          args: [String.t()],
          cd: String.t(),
          env: [{String.t(), String.t()}]
        }

  @doc """
  `program` with `args`, confined to `dir` with no network
  (`platform/FR-133/S4`): it writes under `dir`, reads its own install
  prefix, two directories above the binary, and reaches nothing else. A host
  that cannot enforce a part names it instead of launching without it.
  """
  @spec confine(String.t(), [String.t()], String.t()) ::
          {:ok, confined()} | {:error, {:cannot_enforce, atom(), String.t()}}
  def confine(program, args, dir) when is_binary(program) and is_list(args) and is_binary(dir) do
    ExSandbox.Hardening.Confinement.confine({program, args},
      permit_path: dir,
      permit_read_subpaths: [program |> Path.dirname() |> Path.dirname()],
      egress: :none
    )
  end

  @doc """
  The options every call into `ExSandbox.Hardening.Confinement.confine/2` for
  this CLI must carry.

  Shared by `port_options/3` and `Lagrange.ModelAccess.Cli`'s pre-flight so both
  build the same profile.
  """
  @spec confinement_opts(String.t(), [String.t()], [String.t()]) :: keyword()
  def confinement_opts(permit_path, extra_paths \\ [], candidates \\ @toolchain_candidates)
      when is_binary(permit_path) and is_list(extra_paths) and is_list(candidates) do
    permit_path = real_path(permit_path)

    [
      permit_path: permit_path,
      permit_extra_subpaths:
        permit_extra_subpaths(permit_path) ++
          Enum.map(extra_paths, &real_path/1) ++ toolchain_grants(permit_path, candidates)
    ]
  end

  @doc """
  The confinement option that narrows a launch's network, or none.

  `nil` leaves the network unchanged. `{:loopback_only, port}` (a designer
  launch) leaves the child only the platform's egress proxy. Shared with the
  driver's pre-flight, like `confinement_opts/3`.
  """
  @spec egress_opts(nil | {:loopback_only, :inet.port_number()}) :: keyword()
  def egress_opts(nil), do: []
  def egress_opts(egress), do: [egress: egress]

  # A bridge shell killed by SIGTERM skips its EXIT trap, so a cancelled narrowed
  # launch leaves its empty socket directory. A live bridge has its socket in
  # the directory within 2 s of making it; past this age an empty one has none.
  @stale_bridge_dir_seconds 60

  @doc """
  Removes each empty `ex_sandbox-*` directory under `tmp_dir` older than a
  minute: what cancelled narrowed launches left. A non-empty one, a recent one
  or one this account may not remove is kept.
  """
  @spec sweep_bridge_dirs(String.t() | nil, integer()) :: :ok
  def sweep_bridge_dirs(tmp_dir, now \\ System.os_time(:second))
  def sweep_bridge_dirs(nil, _now), do: :ok

  def sweep_bridge_dirs(tmp_dir, now) do
    cutoff = now - @stale_bridge_dir_seconds

    for dir <- Path.wildcard(Path.join(tmp_dir, "ex_sandbox-*")),
        match?(
          {:ok, %File.Stat{type: :directory, mtime: mtime}} when mtime < cutoff,
          File.lstat(dir, time: :posix)
        ) do
      File.rmdir(dir)
    end

    :ok
  end

  # ⚠️ The command is already resolved and absolute here, so `exec "$@"` does no
  # PATH lookup the child's environment could influence.
  defp stdin_source(opts) do
    case Keyword.get(opts, :input) do
      nil -> Keyword.get(opts, :prompt)
      fifo -> {:input, fifo}
    end
  end

  defp redirect_stdin(command, args, _storage_path, nil) do
    {"/bin/sh", ["-c", @stdin_detach_script, "sh", command | args]}
  end

  defp redirect_stdin(command, args, _storage_path, {:input, fifo}) when is_binary(fifo) do
    {"/bin/sh", ["-c", @stdin_prompt_script, "sh", fifo, command | args]}
  end

  defp redirect_stdin(command, args, storage_path, prompt) when is_binary(prompt) do
    prompt_path = Path.join(storage_path, ".prompt-#{System.unique_integer([:positive])}")
    File.write!(prompt_path, prompt)
    File.chmod!(prompt_path, 0o600)

    {"/bin/sh", ["-c", @stdin_prompt_script, "sh", prompt_path, command | args]}
  end

  defp confine(command, args, storage_path, workspace_path, egress) do
    command = resolve_command(command)

    case ExSandbox.Hardening.Confinement.confine(
           {command, args},
           confinement_opts(storage_path, List.wrap(workspace_path)) ++ egress_opts(egress)
         ) do
      {:ok, %{cmd: cmd, args: confined_args, env: _, cd: _}} ->
        {cmd, confined_args}

      {:error, {:cannot_enforce, capability, detail}} ->
        raise ArgumentError, """
        This host cannot confine the delegated CLI: #{inspect(capability)}

        #{detail}

        Refusing to launch. `ExSandbox.Hardening`'s contract is that an
        implementation which cannot apply a boundary must say so rather than
        return a configuration that silently omits it -- the omission is
        invisible at every layer that does not attempt a breach.
        """
    end
  end

  @doc """
  The cgroup base under which each invocation gets its own scope.

  This is the whole of descendant reaping: without a cgroup the wrapper
  signals its child's process group, and a tool subprocess that leaves that
  group (`setsid`, a daemon) is orphaned.

  Returns `nil` where no usable cgroup v2 exists, probed with
  `ExSandbox.Capability.check(:resource_limits)` rather than inferred from the
  OS, so this and the sandbox agree.
  """
  # ⚠️ The wrapper refuses `--group` without `--controller`, and MuonTrap derives
  # controllers from the limits, so one limit must be set for the group to exist.
  @cgroup_config %{pids_max: 4096}

  @spec cgroup_base() :: String.t() | nil
  def cgroup_base do
    if cgroups_available?() do
      base =
        Lagrange.ModelAccess.Config.of(@config_module)
        |> Keyword.get_lazy(:cgroup_base, fn ->
          "#{Lagrange.Config.product_slug()}/model_access"
        end)

      if controllers_delegated?(base), do: base
    end
  end

  # ⚠️ Usable only if the parent delegates the controllers (cgroup v2 enables
  # them per level). Answers false rather than raising, so the launch proceeds
  # without reaping, reported by `unmet_guarantees/0`.
  defp controllers_delegated?(base) do
    required = @cgroup_config |> Map.keys() |> Enum.map(&controller_for/1) |> Enum.uniq()

    available =
      Path.join(["/sys/fs/cgroup", base, "cgroup.controllers"])
      |> File.read()
      |> case do
        {:ok, contents} -> String.split(contents)
        _ -> parent_controllers(base)
      end

    Enum.all?(required, &(&1 in available))
  end

  defp parent_controllers(base) do
    Path.join(["/sys/fs/cgroup", base])
    |> Path.dirname()
    |> Path.join("cgroup.subtree_control")
    |> File.read()
    |> case do
      {:ok, contents} -> String.split(contents)
      _ -> []
    end
  end

  defp controller_for(:pids_max), do: "pids"
  defp controller_for(key), do: key |> to_string() |> String.split("_") |> hd()

  @doc """
  Whether this host can enforce descendant reaping.
  """
  @spec cgroups_available?() :: boolean()
  def cgroups_available? do
    ExSandbox.Capability.check(:resource_limits).available?
  end

  @doc """
  The file `command` names: looked up in `PATH`, then every link followed,
  since bwrap binds and SBPL rules match the resolved path. Returns a bare
  name unchanged when `PATH` has no such command.
  """
  @spec resolve_command(String.t()) :: String.t()
  def resolve_command(command) when is_binary(command) do
    case ExSandbox.Hardening.Confinement.resolve_executable(command) do
      "/" <> _ = path -> real_path(path)
      unresolved -> unresolved
    end
  end

  # ⚠️ The scrub always applies; `:env` carries the caller's credentials through
  # `invocation_env/1`, which appends the scrub last so it cannot be overridden.
  defp write_home_files!(home, files) do
    Enum.each(files, fn {relative, content} ->
      path = Path.join(home, relative)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, content)
      File.chmod!(path, 0o600)
    end)
  end

  defp put_env(opts, home, bubblewrap?) do
    Keyword.put(
      opts,
      :env,
      Env.invocation_env(Keyword.get(opts, :env, []), home: home, bubblewrap?: bubblewrap?)
    )
  end

  # ⚠️ Omitted rather than nil: MuonTrap's validation raises on a nil path.
  defp put_cgroup_base(opts) do
    case cgroup_base() do
      nil ->
        opts

      base ->
        opts
        |> Keyword.put_new(:cgroup_base, base)
        |> Keyword.put_new(:cgroup, @cgroup_config)
    end
  end

  @doc """
  The guarantees this backend does not provide on this host.

  The static `Backend.unmet/1` table, plus `:cancellation` where the host has
  no cgroups (a tool subprocess that leaves the child's process group
  survives a cancel) and
  `:host_toolchain` where no safe toolchain is reachable.
  """
  @spec unmet_guarantees() :: [{atom(), Backend.guarantee()}]
  def unmet_guarantees, do: unmet_guarantees(host_toolchain())

  @doc """
  The same set, given a `host_toolchain/0`-shaped answer instead of asking the
  host.
  """
  @spec unmet_guarantees({:ok, String.t()} | {:error, term()}) :: [{atom(), Backend.guarantee()}]
  def unmet_guarantees(toolchain) do
    static = Backend.unmet(Lagrange.ModelAccess.Backend.kind())

    static
    |> then(&if cgroups_available?(), do: &1, else: [{:cancellation, cancellation_gap()} | &1])
    |> then(
      &case toolchain_gap(toolchain) do
        nil -> &1
        gap -> [{:host_toolchain, gap} | &1]
      end
    )
  end

  defp toolchain_gap({:ok, _dir}), do: nil

  defp toolchain_gap({:error, {:writable, dir}}) do
    %{
      level: :not_provided,
      note:
        "the toolchain this host points at (#{dir}) is writable by the identity " <>
          "the child runs as, so granting it would let a confined run replace the " <>
          "programs every later run -- and the operator's own unconfined shell -- " <>
          "executes. It is refused rather than granted, so tools this host fronts " <>
          "through a stub are unavailable to the child (model-access/FR-022)"
    }
  end

  defp toolchain_gap({:error, _reason}) do
    %{
      level: :not_provided,
      note:
        "this host offers no toolchain the confined child can reach, so a tool " <>
          "call needing one fails. ⚠️ On a host whose program directories hold the " <>
          "real programs this is the ordinary state and nothing is missing; it is " <>
          "recorded so that a host whose `/usr/bin` holds stubs is distinguishable " <>
          "from one that simply had no tool calls to make (model-access/FR-022)"
    }
  end

  defp cancellation_gap do
    %{
      level: :not_provided,
      note:
        "descendant reaping requires cgroups and this host has none " <>
          "(`cleanup_all_children()` runs only with a cgroup path, muontrap.c). " <>
          "The wrapper signals its child's process group, so the child and " <>
          "everything it left in that group are reaped. " <> leaver_gap(:os.type())
    }
  end

  defp leaver_gap({:unix, :linux}) do
    "A process that started a session or group of its own (`setsid`, a daemon) " <>
      "is adopted by the wrapper, a child subreaper, and reaped on cancellation; " <>
      "one that outlives a child which exited on its own is not swept (FR-011, R18)"
  end

  defp leaver_gap(_os) do
    "A process that started a session or group of its own (`setsid`, a daemon) " <>
      "survives cancellation, so the harness's own SIGTERM teardown is load-bearing " <>
      "rather than a backstop (FR-011, R18)"
  end

  @doc """
  Terminates a launched wrapper port, escalating rather than waiting unbounded.

  Same rule as the `ex_sandbox` node launcher's termination: graceful first,
  escalate on a deadline, never block forever.

  Closing the port sends stdin EOF, on which the wrapper runs SIGTERM, then
  SIGKILL after `delay_to_sigkill`. If the close does not finish within
  `timeout`, the wrapper is SIGKILLed.

  Idempotent: returns `:ok` for an already-closed port.
  """
  @spec terminate(port(), timeout()) :: :ok
  def terminate(port, timeout \\ 5_000) when is_port(port) do
    with {:connected, _pid} <- Port.info(port, :connected) do
      os_pid = os_pid(port)

      # ⚠️ `Port.close/1` can block, so it runs in an abandonable task: a wedged
      # wrapper must not hang the cancellation.
      closer =
        Task.async(fn ->
          try do
            Port.close(port)
          rescue
            ArgumentError -> :ok
          end
        end)

      case Task.yield(closer, timeout) do
        {:ok, _} ->
          :ok

        nil ->
          Task.shutdown(closer, :brutal_kill)
          kill_os_process(os_pid)
      end
    end

    :ok
  end

  defp os_pid(port) do
    case Port.info(port, :os_pid) do
      {:os_pid, pid} -> pid
      nil -> nil
    end
  end

  defp kill_os_process(nil), do: :ok

  defp kill_os_process(os_pid) do
    # ⚠️ Last resort. Without cgroups the harness's children survive this; see
    # `unmet_guarantees/0`.
    System.cmd("kill", ["-KILL", to_string(os_pid)], stderr_to_stdout: true)
    :ok
  rescue
    _ -> :ok
  end
end
