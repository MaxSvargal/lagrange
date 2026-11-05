defmodule Lagrange.ModelAccess.Cli.Env do
  @moduledoc """
  The environment a delegated invocation is launched with.

  The subject is what the child is *allowed to see*: an environment is built by
  naming what goes in rather than by filtering what the platform holds, and a
  value that cannot be printed safely is never printed.
  """
  @moduledoc tier: :internal

  # Runtime calls only (`Launch` aliases this module): asked for the host
  # toolchain so the confinement profile and `PATH` agree.
  alias Lagrange.ModelAccess.Cli.Launch

  require Logger

  # Operators configure `dev_credential_env:` under this key; config is public.
  @config_module Lagrange.ModelAccess.Backend.DelegatedCli

  # Order is preference; read through `credential_env_names/0`.
  @credential_env_names ~w(CLAUDE_CODE_OAUTH_TOKEN)

  # An API key is spent by `Lagrange.ModelAccess.Api` only (`model-access/FR-039`).
  @api_key_env_name "ANTHROPIC_API_KEY"

  # Compile-time names, `[]` unless `config/dev.exs` sets them, so a production
  # build has no credential channel. Values are read at invocation.
  @dev_credential_env_names Application.compile_env(
                              :lagrange_model_access,
                              [@config_module, :dev_credential_env],
                              []
                            )

  @doc """
  The credential this **development** build hands the harness, read from this
  VM's own environment.

  `[]` on every build but `:dev` (the names are compile-time; values are read
  at invocation).

  Needed because on macOS the confined CLI, with an empty `HOME` and no
  keychain access, reports `Not logged in`. Never grant `~/Library/Keychains`
  instead: that would expose every secret in the operator's keychain.

  The credential is set on the child only, and the driver redacts these values
  from failure output. An empty or unset variable is dropped: an empty key is a
  failing credential, not "no credential", and the remedies differ.
  """
  @spec dev_credential_env() :: [{String.t(), String.t()}]
  # On non-dev builds the names are `[]`, so no environment is read at all.
  def dev_credential_env, do: dev_credential_env(@dev_credential_env_names)

  @doc """
  The environment variable names the harness authenticates from.

  Not a scrub list: it answers whether an invocation handed the child anything
  it could log in with. Exhaustive because the child's empty `HOME` and denied
  keychain leave the `:env` list as its only credential channel.
  """
  @spec credential_env_names() :: [String.t()]
  def credential_env_names, do: @credential_env_names

  @doc """
  The variable the platform injects an OAuth token under.

  The CLI reports `apiKeySource: "none"` for a run on this token, the same
  string it reports for a host logged in by subscription, so the report alone
  cannot tell the platform's own credential from none
  (`Lagrange.ModelAccess.Cli.Events.funding_source/3`).
  """
  @spec oauth_token_env_name() :: String.t()
  def oauth_token_env_name, do: "CLAUDE_CODE_OAUTH_TOKEN"

  @doc """
  Whether a credential list names a variable the harness can authenticate from.

  An empty value counts as supplied: to the CLI it is a failing credential, and
  reporting "supply a credential" would mislead the operator.
  """
  @spec credential_supplied?(Enumerable.t()) :: boolean()
  def credential_supplied?(credentials) do
    Enum.any?(credentials, fn
      {name, _value} when is_binary(name) -> name in @credential_env_names
      _other -> false
    end)
  end

  @doc """
  The names `dev_credential_env/0` forwards, as configured for this build.

  The forwarding set, narrower than the recognition set
  (`credential_env_names/0`): names this build hands the child unasked.
  Exposed so `Lagrange.Engine.Roles.Model` forwards the same names.
  """
  @spec dev_credential_env_names() :: [String.t()]
  def dev_credential_env_names, do: @dev_credential_env_names

  @doc """
  `dev_credential_env/0` over an explicit list of names.

  Separate from the compile-time gate so the reading can be exercised on any
  build.
  """
  @spec dev_credential_env([String.t()]) :: [{String.t(), String.t()}]
  def dev_credential_env([]), do: []

  def dev_credential_env(names) when is_list(names) do
    Enum.flat_map(names, fn name ->
      case Lagrange.ModelAccess.Credentials.get(name) do
        "" -> []
        value when is_binary(value) -> [{name, value}]
        nil -> []
      end
    end)
  end

  @doc """
  Merges a build-supplied credential list under a caller's, by name.

  The caller wins: naming a variable is a deliberate per-invocation choice the
  build's convenience credential must not override. Pure, so it is testable on
  builds where `dev_credential_env/0` is `[]`.
  """
  @spec merge_credentials([{String.t(), String.t()}], [{String.t(), String.t()}]) ::
          [{String.t(), String.t()}]
  def merge_credentials(caller_env, build_env) when is_list(caller_env) and is_list(build_env) do
    named_by_caller = MapSet.new(caller_env, fn {name, _value} -> name end)

    caller_env ++
      Enum.reject(build_env, fn {name, _value} -> MapSet.member?(named_by_caller, name) end)
  end

  @doc """
  Environment variables scrubbed from every delegated invocation.

  `CLAUDECODE` is required: inherited, it makes the CLI refuse to launch
  ("cannot be launched inside another Claude Code session"), so every
  invocation fails when the platform itself runs under the CLI. The other two
  are hygiene: they describe a parent session that is not the child's.

  `claude --version` does not trip that guard, so a `--version` liveness probe
  would report healthy exactly where every real invocation fails. That is why
  `availability/0` checks `PATH` instead.
  """
  @spec scrubbed_env_vars() :: [String.t()]
  def scrubbed_env_vars, do: ["CLAUDECODE", "CLAUDE_CODE_SSE_PORT", "CLAUDE_CODE_ENTRYPOINT"]

  @doc """
  The names that place the child's scratch, which a caller may not supply.

  `pinned_env/1` sets `CLAUDE_CODE_TMPDIR` and `TMPPREFIX` inside the
  per-tenant home, and `invocation_env/2` drops them from the caller's set: a
  caller that could set them could move every scratch directory the child
  derives outside the confinement boundary.
  """
  @spec scratch_env_vars() :: [String.t()]
  def scratch_env_vars, do: ["CLAUDE_CODE_TMPDIR", "TMPPREFIX"]

  # The CLI's own memory, off. Its path is keyed by the git root of the child's
  # directory, not the directory itself, so where tenant storage sits inside a
  # checkout (dev: `<repo>/tmp/tenant-storage`) the seeded `MEMORY.md`
  # (`Launch.prepare_agent_home!/2`) is not the file the CLI names, and the
  # child's first turn is a failed read the admin feed shows as an error. The
  # home is wiped per launch, so memory carries nothing; off, the prompt never
  # names the file at all.
  @no_memory_env_name "CLAUDE_CODE_DISABLE_AUTO_MEMORY"

  @bubblewrap_env_name "CLAUDE_CODE_BUBBLEWRAP"

  @doc """
  The `:env` list for one invocation: credentials in, parent session out.

  `credentials` is a keyword list or map of name/value pairs, set on the child
  only. They do not go through the sandbox hardening path, whose forbidden
  fragments rightly reject `API_KEY`/`TOKEN`: a delegated CLI is a trusted
  control-plane process, so it gets a separate channel rather than a hole in
  the sandbox's.

  The environment is built from empty: every VM variable not named here is
  emitted as `{name, nil}` (which unsets it), so the child sees only the pinned
  set (`pinned_env/1`), the caller's credentials and nothing else. This is for
  determinism. The scrubbed names are cleared last, so a caller cannot
  re-introduce `CLAUDECODE`; platform names (scrub, fan-out, scratch) are
  dropped from the caller's set, and so is `ANTHROPIC_API_KEY`: a child never
  holds an API key (`model-access/FR-039`).

  Malformed entries raise `ArgumentError` naming the key, never the value.
  Downstream, `MuonTrap.Options` would put a `"NAME=secret"` string or a
  non-binary value into an exception or blamed arguments, leaking it to logs.
  Every clause raises explicitly (no `FunctionClauseError`), a key is printed
  only if it looks like a variable name, and `nil` values are rejected.
  """
  @spec invocation_env(keyword() | map(), keyword()) :: [{String.t(), String.t() | nil}]
  def invocation_env(credentials \\ [], opts \\ []) do
    # Dropped rather than relying on ordering, which a reorder would break.
    platform_names =
      scrubbed_env_vars() ++
        Enum.map(fan_out_env(), &elem(&1, 0)) ++
        scratch_env_vars() ++ [@no_memory_env_name, @api_key_env_name, @bubblewrap_env_name]

    checked = Enum.map(credentials, &checked_env_pair!/1)
    supplied = Enum.reject(checked, fn {name, _value} -> name in platform_names end)

    if List.keymember?(checked, @api_key_env_name, 0),
      do:
        Logger.warning(
          "#{@api_key_env_name} dropped from a child's environment; an API key runs on :api"
        )

    pinned = pinned_env(opts)
    stated = Enum.map(supplied ++ pinned, fn {name, _value} -> name end)

    cleared =
      System.get_env()
      |> Map.merge(Lagrange.Env.all())
      |> Map.keys()
      |> Enum.reject(&(&1 in stated))
      |> Enum.sort()
      |> Enum.map(&{&1, nil})

    cleared ++ pinned ++ supplied ++ Enum.map(scrubbed_env_vars(), &{&1, nil})
  end

  # The credential-shape guard for `invocation_env/2`. Never interpolate a
  # value or `inspect/1` a caller-supplied term here: that restores the leak.
  defp checked_env_pair!({name, value})
       when (is_binary(name) or is_atom(name)) and is_binary(value),
       do: {to_string(name), value}

  defp checked_env_pair!({name, _value}) when is_binary(name) or is_atom(name) do
    raise ArgumentError,
          "delegated CLI environment: #{env_name_label(name)} was given a value that " <>
            "is not a binary. Pass `{\"NAME\", \"value\"}`. The value is withheld " <>
            "from this message deliberately -- it may be a credential."
  end

  defp checked_env_pair!(entry) do
    raise ArgumentError,
          "delegated CLI environment: #{env_entry_label(entry)} is not a `{name, value}` " <>
            "tuple. Pass `[{\"NAME\", \"value\"}]`, never the `System.cmd` form " <>
            "`[\"NAME=value\"]`. The entry is withheld from this message " <>
            "deliberately -- it may be a credential."
  end

  # A name is printed only once confirmed to look like one.
  defp env_name_label(name) when is_atom(name), do: env_name_label(Atom.to_string(name))
  defp env_name_label(name) when is_binary(name), do: sanitised_env_name(name)

  # A non-pair entry yields a key only if it is a real assignment. Containing
  # `=` is not enough: base32 padding (`"MZXW6YTB======"`) would print the
  # secret, so the value must have a non-`=` character.
  defp env_entry_label(entry) when is_binary(entry) do
    case String.split(entry, "=", parts: 2) do
      [key, value] -> if padding_only?(value), do: "an entry", else: sanitised_env_name(key)
      [_not_an_assignment] -> "an entry"
    end
  end

  defp env_entry_label(_entry), do: "an entry"

  # Resolved from the child's home via `Launch.host_toolchain/2`. No home, no prepend.
  defp prepend_toolchain(path, opts) do
    case Keyword.get(opts, :toolchain, :resolve) do
      :resolve -> prepend(path, resolved_toolchain(opts))
      toolchain -> prepend(path, toolchain)
    end
  end

  defp resolved_toolchain(opts) do
    case Keyword.get(opts, :home) do
      home when is_binary(home) ->
        case Launch.host_toolchain(home) do
          {:ok, dir} -> dir
          {:error, _reason} -> nil
        end

      _ ->
        nil
    end
  end

  defp prepend(path, nil), do: path
  defp prepend(path, dir) when is_binary(dir), do: Path.join(dir, "usr/bin") <> ":" <> path

  defp padding_only?(value), do: value == String.duplicate("=", String.length(value))

  # A security bound alongside `padding_only?/1`; each alone leaves a hole.
  # 40 sits above every real variable name and below credential shapes; do not
  # raise it past 48.
  @max_printable_env_name 40

  defp sanitised_env_name(name) do
    if String.length(name) <= @max_printable_env_name and
         Regex.match?(~r/\A[A-Za-z_][A-Za-z0-9_]*\z/, name),
       do: name,
       else: "an entry"
  end

  # Below the harness defaults (depth 3, 20 concurrent) on purpose: every
  # sub-agent turn reaches the transcript, so fan-out is also the row rate.
  @fan_out_env [
    {"CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH", "2"},
    {"CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS", "8"}
  ]

  @doc """
  The bounds on how deeply and how widely one invocation may delegate. Stated,
  not inherited from the binary's defaults; a caller cannot widen them.
  """
  @spec fan_out_env() :: [{String.t(), String.t()}]
  def fan_out_env, do: @fan_out_env

  # Pinned rather than inherited from the control plane's `PATH`.
  @pinned_path "/usr/bin:/bin:/usr/sbin:/sbin"

  @doc """
  The environment the CLI needs, stated rather than inherited.

  With `:home` (the per-tenant home) this sets `PATH`, `HOME`,
  `CLAUDE_CONFIG_DIR`, `TMPDIR`, `CLAUDE_CODE_TMPDIR` and `TMPPREFIX` plus the
  delegation bounds. `HOME` and `CLAUDE_CONFIG_DIR` are each sufficient alone,
  but with neither the CLI falls back to the operator's `~/.claude`, is denied,
  and exits 0 silently. `TMPDIR` keeps scratch out of the shared `/tmp`.
  `TMPPREFIX` does the same for zsh, which ignores `TMPDIR` and writes
  here-document files under `/tmp/zsh`, denied by the confinement. Without
  `:home` only `PATH` and the bounds are returned, enough for a non-CLI launch.

  Where the host has a toolchain (macOS `/usr/bin` stubs that are unreachable
  under confinement), `<toolchain>/usr/bin` is prepended to `PATH` so the child
  finds the real programs. `DEVELOPER_DIR` is deliberately not set: the stub
  would then write to a denied cache directory and print errors the model
  reads. `:toolchain` may be passed (including `nil`) instead of resolving it
  from `:home`.

  `:bubblewrap?` adds `CLAUDE_CODE_BUBBLEWRAP=1`.
  """
  @spec pinned_env(keyword()) :: [{String.t(), String.t()}]
  def pinned_env(opts \\ []) do
    path = opts |> Keyword.get(:path, @pinned_path) |> prepend_toolchain(opts)

    case Keyword.get(opts, :home) do
      nil ->
        [{"PATH", path} | @fan_out_env] ++ bubblewrap_env(opts)

      home when is_binary(home) ->
        [
          {"PATH", path},
          {"HOME", home},
          {"CLAUDE_CONFIG_DIR", Path.join(home, ".claude")},
          {"TMPDIR", Path.join(home, "tmp")},
          {"CLAUDE_CODE_TMPDIR", Path.join(home, "tmp")},
          {"TMPPREFIX", Path.join([home, "tmp", "zsh"])},
          {@no_memory_env_name, "1"}
          | @fan_out_env
        ] ++ bubblewrap_env(opts)
    end
  end

  # Tells the CLI it is already inside bubblewrap. Without it the CLI refuses
  # `bypassPermissions` at uid 0, which every child sees under
  # `unshare --map-root-user` in production. Set only when the confiner really
  # is bwrap; elsewhere it would wrongly skip the CLI's own sandboxing.
  defp bubblewrap_env(opts) do
    if Keyword.get(opts, :bubblewrap?, false) do
      [{@bubblewrap_env_name, "1"}]
    else
      []
    end
  end
end
