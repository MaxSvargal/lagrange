defmodule LagrangeHost do
  use Lagrange.Boundary

  @moduledoc """
  A product's host, run from the product's own data (`deployment/FR-083`).

  The product keeps `ops/host.exs`, an Elixir map; `load/1` lists its keys. The package's
  roles and scripts are in `priv/`, and `roles_path/2` names the order Ansible searches.
  """

  @config_file "ops/host.exs"
  @own_deploy "ops/host/deploy.sh"
  @lagrange_bin "deps/lagrange/packages/lagrange_host/priv/bin/"
  @defaults %{
    kind: :product,
    release: nil,
    inventory: "ops/ansible/inventory/hosts.yml",
    playbook: "ops/ansible/site.yml",
    roles: "ops/ansible/roles",
    pin: "ops/ansible/tools.pin",
    push_tags: [],
    status: "/usr/local/bin/lagrange-status",
    settle: 120,
    published_sample: :all,
    deploy_remote: "origin",
    fleet: nil,
    instance: nil
  }

  @type config :: %{
          kind: :product | :host | :loop_host,
          release: String.t() | nil,
          inventory: String.t(),
          playbook: String.t(),
          roles: String.t(),
          pin: String.t(),
          push_tags: [String.t()],
          status: String.t(),
          settle: non_neg_integer(),
          published_sample: :all | pos_integer(),
          deploy_remote: String.t(),
          fleet: Path.t() | nil,
          instance: String.t() | nil
        }

  @doc "The term the Elixir data file at `path` evaluates to: a host file or a fleet file."
  @spec data!(Path.t()) :: term()
  def data!(path) do
    {data, _binding} = Code.eval_file(path)
    data
  end

  @doc """
  The product's or the host repo's `ops/host.exs` under `root`, with the defaults filled in.

  A host declaration has no release and its inventory lists `lagrange_tenants` without
  `lagrange_host`. A product's inventory sets at most one of the two (`deployment/FR-227`).

  The keys of `ops/host.exs`:

  * `kind` -- `:product`, the default, or `:host` for a host repo, which declares the
    machine and its tenants and has no release (`deployment/FR-227`).
  * `kind: :loop_host` -- a machine that runs coding loops and serves nothing: no `release`,
    its inventory lists it under the `loop` group, and `lagrange_loop_owner`,
    `lagrange_loop_repos` and `lagrange_loop_claude_accounts` hold its rows (`deployment/FR-247`).
  * `release` -- the Mix release name, required of a product and refused of a host.
  * `inventory`, `playbook` -- the Ansible inventory and playbook, relative to the product root.
  * `roles` -- the product's own roles directory; a role there shadows the package's role of the same name.
  * `pin` -- the file naming `ANSIBLE_CORE`, the Ansible release `host.converge` runs under.
  * `push_tags` -- the playbook tags a push deploy converges on its host before it sends the
    checkout, in place of `runtime` (`deployment/FR-267`).
  * `status` -- the host's status reader, `/usr/local/bin/<release>-status` for a host guest.
  * `settle` -- the seconds `host.deploy` reads the journal for after a cutover, 120.
  * `published_sample` -- how many published hostnames `host.deploy` requests after a
    cutover, `:all` or a count (`deployment/FR-311`).
  * `deploy_remote` -- the git remote holding the product's trunk, `"origin"` by default:
    `host.deploy` checks HEAD against its default branch (`deployment/FR-312`) and keeps the
    live commit at its `refs/deployed/<host>` (`deployment/FR-1942`, `deployment/FR-1943`).
  * `fleet` -- a fleet file, relative to the repository, whose links this host takes at
    converge (`deployment/FR-479`).
  """
  @spec load(Path.t()) :: config()
  def load(root) do
    path = Path.join(root, @config_file)

    File.regular?(path) ||
      raise ArgumentError, "#{path} is missing; a product keeps its host data in #{@config_file}"

    config = Map.merge(@defaults, Map.new(data!(path)))
    inventory = LagrangeHost.Inventory.load(config, root)
    declared!(config, path, LagrangeHost.Inventory.plays(inventory, config))

    with %{published_sample: sample}
         when sample != :all and not (is_integer(sample) and sample > 0) <-
           config,
         do:
           raise(
             ArgumentError,
             "#{path}: published_sample is #{inspect(sample)}; set :all or a positive count"
           )

    with %{deploy_remote: remote} when not (is_binary(remote) and remote != "") <- config,
         do:
           raise(
             ArgumentError,
             "#{path}: deploy_remote is #{inspect(remote)}; set the name of a git remote"
           )

    with %{kind: :loop_host} <- config,
         {:error, message} <- LagrangeHost.Inventory.loop_rows(inventory),
         do: raise(ArgumentError, message)

    config
  end

  defp declared!(%{kind: :product, release: release}, path, plays) do
    is_binary(release) || raise ArgumentError, "#{path} names no `release`"
    with {:error, message} <- plays, do: raise(ArgumentError, message)
  end

  defp declared!(%{kind: :host, release: nil}, path, plays) do
    case plays do
      {:ok, [:host]} ->
        :ok

      {:ok, [:tenant]} ->
        raise ArgumentError,
              "#{path} declares a host, and its inventory sets lagrange_host, which a tenant sets to name its host"

      {:ok, [:host, :tenant]} ->
        raise ArgumentError,
              "#{path} declares a host, and its inventory lists no lagrange_tenants"

      {:error, message} ->
        raise ArgumentError, message
    end
  end

  defp declared!(%{kind: :host}, path, _plays),
    do: raise(ArgumentError, "#{path} declares a host, which has no `release`; remove it")

  defp declared!(%{kind: :loop_host, release: nil}, _path, plays),
    do: with({:error, message} <- plays, do: raise(ArgumentError, message))

  defp declared!(%{kind: :loop_host}, path, _plays),
    do:
      raise(
        ArgumentError,
        "#{path} declares a loop host, and a loop host has no `release`; remove it"
      )

  defp declared!(%{kind: kind}, path, _plays),
    do:
      raise(
        ArgumentError,
        "#{path} sets kind #{inspect(kind)}; a kind is :product, :host or :loop_host"
      )

  @doc """
  `config` acting on the instance `name`, or `config` itself when `name` is nil. A host repo's
  instance is a `lagrange_tenants` row whose `release:` is the product's (`deployment/FR-2213`);
  a tenant's is a name its `lagrange_instances` lists, whose row the host's ledger holds
  (`deployment/FR-2304`). Any other name raises naming the product's instances.
  """
  @spec instance!(config(), Path.t(), String.t() | nil) :: config()
  def instance!(config, _root, nil), do: config

  def instance!(config, root, name) do
    inventory = LagrangeHost.Inventory.load(config, root)
    {source, instances} = instances(inventory, config)

    if name in instances do
      %{config | instance: name, status: "/usr/local/bin/#{name}-status"}
    else
      named = if instances == [], do: "none", else: Enum.join(instances, ", ")

      Mix.raise(
        "--instance #{name} names no #{source} of release #{config.release} in " <>
          "#{config.inventory}; its instances are #{named}, and production deploys without --instance"
      )
    end
  end

  @doc false
  @spec tenant?(LagrangeHost.Inventory.t(), config()) :: boolean()
  def tenant?(inventory, config),
    do: LagrangeHost.Inventory.plays(inventory, config) == {:ok, [:tenant]}

  defp instances(inventory, config) do
    if tenant?(inventory, config) do
      names = LagrangeHost.Inventory.get(inventory, "lagrange_instances")

      {"entry of lagrange_instances",
       for(name <- List.wrap(names), is_binary(name), name != config.release, do: name)}
    else
      tenants =
        case LagrangeHost.Inventory.get(inventory, "lagrange_tenants") do
          rows when is_list(rows) -> rows
          _none -> []
        end

      {"instance row",
       for(%{"name" => row, "release" => release} <- tenants, release == config.release, do: row)}
    end
  end

  @doc "The name every per-instance account, path and unit carries: the instance's, else the release's."
  @spec name(config()) :: String.t()
  def name(config), do: Map.get(config, :instance) || config.release

  @doc "The name of the host's live commit ref: the host's, with the instance's after a dot."
  @spec trunk_host(config(), String.t()) :: String.t()
  def trunk_host(%{instance: nil}, host), do: host
  def trunk_host(config, host), do: "#{host}.#{config.instance}"

  @doc false
  @spec instance_env(config()) :: [{String.t(), String.t()}]
  def instance_env(%{instance: nil}), do: []
  def instance_env(config), do: [{"LAGRANGE_RELEASE", config.release}]

  @doc false
  @spec workstation_script(config(), Path.t(), String.t()) ::
          {Path.t(), [{String.t(), String.t()}]}
  def workstation_script(config, root, name) do
    own = Path.join([root, "ops/host", name])

    if File.regular?(own),
      do: {own, []},
      else:
        {Path.join([priv(), "bin", name]),
         [{"LAGRANGE_PRODUCT", name(config)} | instance_env(config)]}
  end

  @doc false
  @spec host_command(config(), :status | :capabilities | :health | :eval) :: [String.t()]
  def host_command(config, :status), do: ["sudo", config.status]

  def host_command(config, action) when action in [:capabilities, :health, :eval] do
    script =
      Map.fetch!(
        %{capabilities: "probe-capabilities.sh", health: "host-health.sh", eval: "host-eval.sh"},
        action
      )

    [
      "sudo",
      "-n",
      "env",
      "LAGRANGE_PRODUCT=#{name(config)}",
      "/opt/#{name(config)}/build/" <> @lagrange_bin <> script
    ]
  end

  @doc false
  @spec host_command(config(), :deploy | :rollback, Path.t()) :: [String.t()]
  def host_command(config, action, root) when action in [:deploy, :rollback] do
    flag = if action == :deploy, do: "--host", else: "--rollback"
    name = name(config)
    build = "/opt/#{name}/build/"

    if File.regular?(Path.join(root, @own_deploy)),
      do: ["sudo", "-n", build <> @own_deploy, flag],
      else:
        [
          "sudo",
          "-n",
          "-u",
          "#{name}-deploy",
          "env",
          "LAGRANGE_PRODUCT=#{name}"
          | for(
              {key, value} <- instance_env(config) ++ steps_env(config, root),
              do: "#{key}=#{value}"
            )
        ] ++ ["/usr/local/lib/lagrange/#{name}/bin/deploy.sh", flag]
  end

  @doc false
  @spec steps_env(config(), Path.t()) :: [{String.t(), String.t()}]
  def steps_env(config, root) do
    case LagrangeHost.Playbook.steps(config, root) do
      [] -> []
      steps -> [{"LAGRANGE_DEPLOY_STEPS", Enum.join(steps, "\n")}]
    end
  end

  @doc "The package's roles directory."
  @spec package_roles() :: Path.t()
  def package_roles, do: Application.app_dir(:lagrange_host, "priv/ansible/roles")

  @doc "The package's `priv` directory."
  @spec priv() :: Path.t()
  def priv, do: Application.app_dir(:lagrange_host, "priv")

  @doc """
  The demo product root the package ships: an `ops/host.exs` naming release `demo` and an
  `ops/ansible` holding the package's pin. `mix host.rehearse` runs a package's scenario
  against it from a checkout without `ops/host.exs` (`deployment/FR-226`).
  """
  @spec demo_root() :: Path.t()
  def demo_root, do: Path.join(priv(), "demo")

  @doc """
  The roles path Ansible searches: the product's roles, this package's, then every other package's.

  The package's roles and scripts are in `priv/`, and `host.converge` hands Ansible the
  product's roles first, then the package's, then those of every other package that keeps a
  `priv/ansible/roles/roles.exs` (`LagrangeHost.Playbook`).
  """
  @spec roles_path(config(), Path.t()) :: String.t()
  def roles_path(config, root),
    do: Enum.join([Path.expand(config.roles, root) | LagrangeHost.Playbook.package_dirs()], ":")

  @doc "The Ansible release the product's pin file names, else the one this package pins."
  @spec ansible_core(config(), Path.t()) :: String.t()
  def ansible_core(config, root), do: tool_pin(config, root, "ANSIBLE_CORE")

  defp tool_pin(config, root, name) do
    pins = [Path.expand(config.pin, root), Path.join(priv(), "ansible/tools.pin")]

    Enum.find_value(pins, fn pin ->
      with {:ok, text} <- File.read(pin),
           [_, version] <- Regex.run(~r/^#{name}=(\S+)/m, text),
           do: version,
           else: (_ -> nil)
    end) || raise ArgumentError, "#{hd(pins)} names no #{name}"
  end

  @doc """
  The command `mix host.lint` runs (`deployment/FR-281`): the pinned ansible-lint over the
  playbook the converge runs, with the converge's roles path and collections, and the product's
  `.ansible-lint` when it keeps one.
  """
  @spec lint(config(), Path.t()) :: {String.t(), [String.t()], keyword()}
  def lint(config, root) do
    {uvx, _converge, opts} = converge(config, root)
    own = Path.join(root, ".ansible-lint")

    args =
      ["--from", "ansible-lint==" <> tool_pin(config, root, "ANSIBLE_LINT")] ++
        ["--with", "ansible-core==" <> ansible_core(config, root), "ansible-lint"] ++
        ["--offline", "--parseable"] ++
        if(File.regular?(own), do: ["-c", own], else: []) ++
        [Path.expand(config.playbook, root)]

    {uvx, args, opts}
  end

  @doc """
  The command `host.converge` runs: `{executable, args, opts}` for `System.cmd/3`.

  `:check` adds `--check --diff`, `:limit` names the host (`-l`), and `:args` appends further `ansible-playbook` arguments.
  `:vars` is the environment `LagrangeHost.Proxy` reads, the system's by default. `:check_report`
  is the file the run writes what it proved to (`deployment/FR-197`).
  """
  @spec converge(config(), Path.t(), keyword()) :: {String.t(), [String.t()], keyword()}
  def converge(config, root, opts \\ []) do
    playbook = Path.expand(config.playbook, root)
    vars = Keyword.get(opts, :vars, System.get_env())

    args =
      ["--from", "ansible-core==" <> ansible_core(config, root), "ansible-playbook", playbook] ++
        ["-i", Path.expand(config.inventory, root)] ++
        if(opts[:check], do: ["--check", "--diff"], else: []) ++
        if(opts[:limit], do: ["-l", opts[:limit]], else: []) ++ Keyword.get(opts, :args, [])

    env = [
      {"ANSIBLE_ROLES_PATH", roles_path(config, root)},
      {"ANSIBLE_COLLECTIONS_PATH", collections_path(playbook)},
      {"LAGRANGE_HOST_ANSIBLE", Path.dirname(playbook)},
      {"LAGRANGE_REPO_ROOT", root},
      {"LAGRANGE_PRODUCT", name(config)},
      {"LAGRANGE_SERVICES_FILE",
       Path.join(
         Map.get(vars, "LAGRANGE_PATH") || Path.join(root, "deps/lagrange"),
         "services.env"
       )}
      | check_report(opts[:check_report]) ++
          ssh_patience(vars) ++ LagrangeHost.Proxy.env(vars)
    ]

    {"uvx", args, [cd: Path.dirname(playbook), env: env, stderr_to_stdout: true]}
  end

  defp collections_path(playbook),
    do:
      Enum.join(
        [
          Path.join(Path.dirname(playbook), ".collections"),
          Path.join(ansible_dir(), ".collections")
        ],
        ":"
      )

  @doc false
  @spec ansible_dir() :: Path.t()
  def ansible_dir, do: Path.join(priv(), "ansible")

  # ssh retries and a connect timeout for the play (`deployment/FR-9343`), and pipelining,
  # one ssh session per task, which a loaded host converges several times faster with; each
  # unless the caller's environment sets it.
  @ssh_patience [
    {"ANSIBLE_SSH_RETRIES", "3"},
    {"ANSIBLE_TIMEOUT", "30"},
    {"ANSIBLE_PIPELINING", "1"}
  ]

  defp ssh_patience(vars),
    do: for({name, _value} = pair <- @ssh_patience, vars[name] in [nil, ""], do: pair)

  defp check_report(nil), do: []

  defp check_report(path) do
    [
      {"ANSIBLE_CALLBACK_PLUGINS", Path.join(priv(), "ansible/callback_plugins")},
      {"ANSIBLE_CALLBACKS_ENABLED", "lagrange_check"},
      {"LAGRANGE_CHECK_REPORT", path}
    ]
  end
end
