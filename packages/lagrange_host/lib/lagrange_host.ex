defmodule LagrangeHost do
  use Boundary

  @moduledoc """
  A product's host, run from the product's own data (`deployment/FR-083`).

  The product keeps `ops/host.exs`, an Elixir map:

  * `release` -- the Mix release name, required.
  * `inventory`, `playbook` -- the Ansible inventory and playbook, relative to the product root.
  * `roles` -- the product's own roles directory; a role there shadows the package's role of the same name.
  * `pin` -- the file naming `ANSIBLE_CORE`, the Ansible release `host.converge` runs under.
  * `push_tags` -- the playbook tags a push-deploy converges before it sends the checkout.

  The package's roles and scripts are in `priv/`, and `host.converge` hands Ansible the
  product's roles first, then the package's, then those of every other package that keeps a
  `priv/ansible/roles/roles.exs` (`LagrangeHost.Playbook`).
  """

  @config_file "ops/host.exs"
  @defaults %{
    release: nil,
    inventory: "ops/ansible/inventory/hosts.yml",
    playbook: "ops/ansible/site.yml",
    roles: "ops/ansible/roles",
    pin: "ops/ansible/tools.pin",
    push_tags: []
  }

  @type config :: %{
          release: String.t(),
          inventory: String.t(),
          playbook: String.t(),
          roles: String.t(),
          pin: String.t(),
          push_tags: [String.t()]
        }

  @doc "The product's `ops/host.exs` under `root`, with the defaults filled in."
  @spec load(Path.t()) :: config()
  def load(root) do
    path = Path.join(root, @config_file)

    File.regular?(path) ||
      raise ArgumentError, "#{path} is missing; a product keeps its host data in #{@config_file}"

    {data, _binding} = Code.eval_file(path)
    config = Map.merge(@defaults, Map.new(data))

    is_binary(config.release) ||
      raise ArgumentError, "#{path} names no `release`"

    config
  end

  @doc false
  @spec host_command(config(), :deploy | :rollback | :status) :: [String.t()]
  def host_command(config, :deploy),
    do: ["sudo", "-n", "/opt/#{config.release}/build/ops/host/deploy.sh", "--host"]

  def host_command(config, :rollback),
    do: ["sudo", "-n", "/opt/#{config.release}/build/ops/host/deploy.sh", "--rollback"]

  def host_command(_config, :status), do: ["sudo", "/usr/local/bin/lagrange-status"]

  @doc "The package's roles directory."
  @spec package_roles() :: Path.t()
  def package_roles, do: Application.app_dir(:lagrange_host, "priv/ansible/roles")

  @doc "The package's `priv` directory."
  @spec priv() :: Path.t()
  def priv, do: Application.app_dir(:lagrange_host, "priv")

  @doc "The roles path Ansible searches: the product's roles, this package's, then every other package's."
  @spec roles_path(config(), Path.t()) :: String.t()
  def roles_path(config, root),
    do: Enum.join([Path.expand(config.roles, root) | LagrangeHost.Playbook.package_dirs()], ":")

  @doc "The Ansible release the product's pin file names."
  @spec ansible_core(config(), Path.t()) :: String.t()
  def ansible_core(config, root) do
    pin = Path.expand(config.pin, root)

    case Regex.run(~r/^ANSIBLE_CORE=(\S+)/m, File.read!(pin)) do
      [_, version] -> version
      nil -> raise ArgumentError, "#{pin} names no ANSIBLE_CORE"
    end
  end

  @doc """
  The command `host.converge` runs: `{executable, args, opts}` for `System.cmd/3`.

  `:check` adds `--check --diff`, `:limit` names the host (`-l`), and `:args` appends further `ansible-playbook` arguments.
  """
  @spec converge(config(), Path.t(), keyword()) :: {String.t(), [String.t()], keyword()}
  def converge(config, root, opts \\ []) do
    playbook = Path.expand(config.playbook, root)

    args =
      ["--from", "ansible-core==" <> ansible_core(config, root), "ansible-playbook", playbook] ++
        ["-i", Path.expand(config.inventory, root)] ++
        if(opts[:check], do: ["--check", "--diff"], else: []) ++
        if(opts[:limit], do: ["-l", opts[:limit]], else: []) ++ Keyword.get(opts, :args, [])

    env = [
      {"ANSIBLE_ROLES_PATH", roles_path(config, root)},
      {"AXONN_HOST_ANSIBLE", Path.dirname(playbook)},
      {"AXONN_REPO_ROOT", root},
      {"LAGRANGE_PRODUCT", config.release}
    ]

    {"uvx", args, [cd: Path.dirname(playbook), env: env, stderr_to_stdout: true]}
  end
end
