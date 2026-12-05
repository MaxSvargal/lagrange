defmodule LagrangeHost.Molecule do
  @moduledoc """
  Runs a Molecule scenario against a systemd container, as `host.rehearse SCENARIO`
  (`deployment/FR-079`). The scenario is the product's `ops/ansible/molecule/NAME`, this
  package's, or that of another package keeping roles (`deployment/FR-095`). A scenario marked
  `smoke: true` in its `molecule.yml` starts from the bare image, every other one from the image
  with the roles' packages baked in (`LagrangeHost.Molecule.Image`, `testing/FR-1090`).
  """

  @user "lima"
  @heavy_run Gatehouse.HeavyRun

  alias LagrangeHost.Molecule.{Engine, Image, Reach, Render}

  @type runner :: (String.t(), [String.t()], keyword() -> {String.t(), non_neg_integer()})

  @doc "The directory holding scenario `name`: the product's first, then this package's, then the others'."
  @spec scenario(LagrangeHost.config() | nil, Path.t(), String.t()) ::
          {:ok, Path.t()} | :error
  def scenario(config, root, name) do
    config
    |> homes(root)
    |> Enum.find(&File.dir?(Path.join([&1, "molecule", name])))
    |> case do
      nil -> :error
      dir -> {:ok, dir}
    end
  end

  @doc "The scenarios the product and the packages keep, by name."
  @spec scenarios(LagrangeHost.config() | nil, Path.t()) :: [String.t()]
  def scenarios(config, root) do
    config
    |> homes(root)
    |> Enum.flat_map(&Path.wildcard(Path.join([&1, "molecule", "*"])))
    |> Enum.filter(&File.dir?/1)
    |> Enum.map(&Path.basename/1)
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc """
  The role directories scenario `name` converges, as `converge.yml` and the rest of the scenario's
  folder name them under `roles:`, `include_role` and `import_role`, and as the reached roles' tasks
  and `meta/main.yml` dependencies do (`testing/FR-1005`). A scenario that names a role by a template
  reaches every role. Raises when no scenario has the name.
  """
  @spec reaches(LagrangeHost.config() | nil, Path.t(), String.t()) :: [Path.t()]
  def reaches(config, root, name) do
    {:ok, home} = scenario(config, root, name) |> scenario_or_raise(config, root, name)
    Reach.roles(Path.join([home, "molecule", name]), role_roots(config, root))
  end

  @doc """
  What rendering scenario `name`'s converge finds, with no container: each undefined name, each
  name the scenario lists unbound, and each include it cannot follow (`testing/FR-1004`).
  `opts` go to `LagrangeHost.Molecule.Render.scenario/4`. Raises when no scenario has the name.
  """
  @spec render(LagrangeHost.config() | nil, Path.t(), String.t(), keyword()) ::
          [Render.finding()]
  def render(config, root, name, opts \\ []) do
    {:ok, home} = scenario(config, root, name) |> scenario_or_raise(config, root, name)

    # The product a run converges: the demo root where there is none (`deployment/FR-226`).
    {product, product_root} =
      if config,
        do: {config, root},
        else: {LagrangeHost.load(LagrangeHost.demo_root()), LagrangeHost.demo_root()}

    env = [
      {"LAGRANGE_ROLES_PATH", LagrangeHost.roles_path(product, product_root)},
      {"LAGRANGE_HOST_ANSIBLE", LagrangeHost.Playbook.dir(product, product_root)},
      {"LAGRANGE_REPO_ROOT", product_root},
      {"LAGRANGE_PRODUCT", product.release}
    ]

    Render.scenario(
      Path.join([home, "molecule", name]),
      role_roots(config, root),
      LagrangeHost.ansible_core(product, product_root),
      Keyword.update(opts, :env, env, &(env ++ &1))
    )
  end

  @doc """
  The scenarios whose converged roles hold a file that `git diff --name-only RANGE` lists in the
  checkout at `root`, by name (`testing/FR-1005`). A file under the Ansible tree outside every role
  and every scenario folder names every scenario, and a file of a scenario's own folder names that
  scenario alone. With no config, as in the Lagrange checkout, only the packages' scenarios and
  roles count.
  """
  @spec affected(LagrangeHost.config() | nil, Path.t(), String.t()) :: [String.t()]
  def affected(config, root, range) do
    case System.cmd("git", ["diff", "--name-only", range], cd: root, stderr_to_stdout: true) do
      {out, 0} -> affected_by(config, root, String.split(out, "\n", trim: true))
      {out, status} -> raise ArgumentError, "git diff #{range} exited #{status}: #{out}"
    end
  end

  @doc false
  @spec affected_by(LagrangeHost.config() | nil, Path.t(), [Path.t()]) :: [String.t()]
  def affected_by(config, root, files) do
    names = scenarios(config, root)
    homes = config |> homes(root) |> Enum.map(&real/1)
    role_roots = config |> role_roots(root) |> Enum.map(&real/1)

    reached =
      Map.new(names, fn name ->
        {name, config |> reaches(root, name) |> Enum.map(&real/1) |> MapSet.new()}
      end)

    kinds =
      files |> Enum.map(&real(Path.expand(&1, root))) |> Enum.map(&kind(&1, homes, role_roots))

    Enum.filter(names, fn name ->
      Enum.any?(kinds, fn
        :all -> true
        {:scenario, other} -> other == name
        {:role, dir} -> MapSet.member?(reached[name], dir)
        :none -> false
      end)
    end)
  end

  @doc """
  The globs, from the checkout `root`, of the files that can change the outcome of scenario `name`
  beyond its test file's closure: the scenario's folder, each role it reaches, the Ansible files under
  no role, and the harness it runs in (`testing/FR-1072`). `:error` when no package keeps the scenario.
  """
  @spec inputs(Path.t(), String.t()) :: {:ok, [String.t()]} | :error
  def inputs(root, name) do
    homes =
      for manifest <- package_manifests(root), do: manifest |> Path.dirname() |> Path.dirname()

    roots = Enum.map(homes, &Path.join(&1, "roles"))

    case Enum.find(homes, &File.dir?(Path.join([&1, "molecule", name]))) do
      nil ->
        :error

      home ->
        roles = Reach.roles(Path.join([home, "molecule", name]), roots)

        paths =
          [Path.join([home, "molecule", name, "**"])] ++
            Enum.map(roles, &Path.join(&1, "**")) ++
            [Path.join([home, "roles", "*"])] ++ outside_roles(home) ++ harness(root)

        {:ok, Enum.map(paths, &Path.relative_to(&1, root))}
    end
  end

  @harness ~w(packages/lagrange_host/priv/molecule/Dockerfile.molecule
              packages/lagrange_host/priv/bin/** ops/ansible/tools.pin services.env)

  defp harness(root), do: Enum.map(@harness, &Path.join(root, &1))

  defp outside_roles(home) do
    for entry <- File.ls!(home), entry not in ["roles", "molecule"] do
      path = Path.join(home, entry)
      if File.dir?(path), do: Path.join(path, "**"), else: path
    end
  end

  defp package_manifests(root) do
    kernel = "packages/lagrange_host"

    root
    |> Path.join("packages/*/priv/ansible/roles/roles.exs")
    |> Path.wildcard()
    |> Enum.sort_by(&{not String.contains?(&1, kernel <> "/"), &1})
  end

  defp kind(path, homes, role_roots) do
    in_roots = Enum.find_value(role_roots, &under(path, &1))
    in_home = Enum.find_value(homes, &under(path, &1))

    case {in_roots, in_home} do
      {{root, [role, _ | _]}, _} -> {:role, Path.join(root, role)}
      {{_root, _file_or_role}, _} -> :all
      {nil, {_home, ["molecule", name | _]}} -> {:scenario, name}
      {nil, {_home, _}} -> :all
      {nil, nil} -> :none
    end
  end

  defp under(path, dir) do
    case Path.relative_to(path, dir) do
      ^path -> nil
      rel -> {dir, Path.split(rel)}
    end
  end

  defp real(path), do: path |> Path.expand() |> Path.split() |> resolve("/", 0)

  defp resolve([], acc, _depth), do: acc
  defp resolve(["/" | rest], _acc, depth), do: resolve(rest, "/", depth)

  defp resolve([part | rest], acc, depth) do
    path = Path.join(acc, part)

    case depth < 32 && File.read_link(path) do
      {:ok, target} ->
        linked = target |> Path.expand(acc) |> Path.split() |> resolve("/", depth + 1)
        resolve(rest, linked, depth)

      _no_link ->
        resolve(rest, path, depth)
    end
  end

  defp role_roots(nil, _root), do: LagrangeHost.Playbook.package_dirs()
  defp role_roots(config, root), do: config |> LagrangeHost.roles_path(root) |> String.split(":")

  @doc """
  Runs `name` and returns `:ok` or `{:error, step, output}`. `opts`: `:runner` (default
  `System.cmd/3`), `:state` (where the ssh key lives), `:port` (default: one Docker picks),
  `:image_dir` (default: `LagrangeHost.Molecule.Image.dir/0`).
  Each run has a container of its own and removes only that one (`deployment/FR-098/S4`); a port
  Docker picked that another socket holds is given up for a new pick, up to three tries.
  A real run waits its turn on the machine, where Gatehouse is loaded (`testing/FR-935`).
  """
  @spec run(LagrangeHost.config(), Path.t(), String.t(), keyword()) ::
          :ok | {:error, String.t(), String.t()}
  def run(config, root, name, opts \\ []) do
    {:ok, project} = scenario(config, root, name) |> scenario_or_raise(config, root, name)

    if Keyword.has_key?(opts, :runner) do
      converge(config, root, name, project, opts)
    else
      case in_turn("molecule " <> name, fn -> converge(config, root, name, project, opts) end) do
        :cancelled -> {:error, "turn", "not run: the push gate it runs in is already red"}
        result -> result
      end
    end
  end

  defp in_turn(label, fun) do
    if Code.ensure_loaded?(@heavy_run),
      do: apply(@heavy_run, :turn, [label, fun]),
      else: fun.()
  end

  defp converge(config, root, name, project, opts) do
    runner = Keyword.get(opts, :runner, &cmd/3)
    state = Keyword.get_lazy(opts, :state, &state_dir/0)
    key = Path.join(state, "rehearse_ed25519")
    container = "lagrange-molecule-#{name}-#{System.pid()}-#{System.unique_integer([:positive])}"

    try do
      with :ok <- step(runner, "key", "ssh-keygen", keygen(key), key, state),
           {:ok, image} <- image(runner, opts, key, Path.join([project, "molecule", name])),
           :ok <- start(runner, container, opts[:port], image),
           {:ok, port} <- port(runner, container, opts[:port]),
           :ok <- wait(runner, key, port),
           :ok <- collections(runner, config, root, project),
           :ok <- molecule(runner, config, root, project, name, key, port) do
        :ok
      end
    after
      runner.("docker", ["rm", "-f", "-v", container], stderr_to_stdout: true)
    end
  end

  defp homes(nil, _root), do: Enum.map(LagrangeHost.Playbook.package_dirs(), &Path.dirname/1)

  defp homes(config, root),
    do: [
      LagrangeHost.Playbook.dir(config, root)
      | Enum.map(LagrangeHost.Playbook.package_dirs(), &Path.dirname/1)
    ]

  defp scenario_or_raise({:ok, _} = ok, _config, _root, _name), do: ok

  defp scenario_or_raise(:error, config, root, name) do
    raise ArgumentError,
          "no Molecule scenario #{name}; there are #{Enum.join(scenarios(config, root), ", ")}"
  end

  defp state_dir, do: Path.join(System.user_home!(), ".local/state/lagrange/rehearse")

  defp keygen(key), do: ["-q", "-t", "ed25519", "-N", "", "-f", key]

  defp step(runner, name, exe, args, key, state) do
    if name == "key" and File.exists?(key) do
      :ok
    else
      if name == "key", do: File.mkdir_p!(state)

      case runner.(exe, args, stderr_to_stdout: true) do
        {_, 0} -> :ok
        {out, _} -> {:error, name, out}
      end
    end
  end

  defp image(runner, opts, key, scenario) do
    stage = if smoke?(scenario), do: :bare, else: :pkgs
    Image.ensure(runner, Keyword.get_lazy(opts, :image_dir, &Image.dir/0), key, stage)
  end

  defp smoke?(scenario) do
    match?(
      {:ok, %{"smoke" => true}},
      YamlElixir.read_from_file(Path.join(scenario, "molecule.yml"))
    )
  end

  # ⚠️ A rootless engine picks the port blind to the host's sockets and to other accounts'
  # engines, so the pick can be taken; the engine picks another on the next run.
  defp start(runner, container, port, image, tries \\ 3) do
    case step(runner, "container", "docker", container(container, port, image), [], []) do
      {:error, _, out} = error when is_nil(port) and tries > 1 ->
        if out =~ "address already in use" do
          runner.("docker", ["rm", "-f", "-v", container], stderr_to_stdout: true)
          start(runner, container, port, image, tries - 1)
        else
          error
        end

      result ->
        result
    end
  end

  defp port(_runner, _container, port) when is_integer(port), do: {:ok, port}

  defp port(runner, container, nil) do
    case runner.("docker", ["port", container, "22/tcp"], stderr_to_stdout: true) do
      {out, 0} ->
        case Regex.run(~r/:(\d+)\s*$/m, out) do
          [_, port] -> {:ok, String.to_integer(port)}
          nil -> {:error, "port", out}
        end

      {out, _} ->
        {:error, "port", out}
    end
  end

  defp container(name, port, image) do
    [
      "run",
      "-d",
      "--name",
      name,
      "--privileged",
      "--cgroupns=host",
      "--device",
      "/dev/net/tun",
      "-v",
      "/sys/fs/cgroup:/sys/fs/cgroup:rw",
      "--tmpfs",
      "/run",
      "--tmpfs",
      "/run/lock",
      "-p",
      "127.0.0.1:#{port}:22",
      image
    ]
  end

  defp wait(runner, key, port, tries \\ 30) do
    probe = [
      "-i",
      key,
      "-p",
      to_string(port),
      "-o",
      "StrictHostKeyChecking=no",
      "-o",
      "UserKnownHostsFile=/dev/null",
      "-o",
      "BatchMode=yes",
      "#{@user}@127.0.0.1",
      "true"
    ]

    case runner.("ssh", probe, stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      {out, _} when tries <= 1 ->
        {:error, "ssh", out}

      _ ->
        Process.sleep(1000)
        wait(runner, key, port, tries - 1)
    end
  end

  defp collections(runner, config, root, project) do
    install = fn args ->
      case runner.("uvx", args, cd: project, stderr_to_stdout: true) do
        {_, 0} -> 0
        {out, status} -> raise "ansible-galaxy exited #{status}: #{out}"
      end
    end

    LagrangeHost.Tools.ensure_dir(config, root, project, install: install)
    :ok
  rescue
    e in RuntimeError -> {:error, "collections", Exception.message(e)}
  end

  defp molecule(runner, config, root, project, name, key, port) do
    args = [
      "--from",
      "molecule==" <> pin(config, root, "MOLECULE"),
      "--with",
      "ansible-core==" <> pin(config, root, "ANSIBLE_CORE"),
      "molecule",
      "test",
      "-s",
      name
    ]

    env = [
      {"LIMA_SSH_PORT", to_string(port)},
      {"LIMA_SSH_USER", @user},
      {"LIMA_SSH_KEY", key},
      {"LAGRANGE_ROLES_PATH", LagrangeHost.roles_path(config, root)},
      {"LAGRANGE_HOST_ANSIBLE", LagrangeHost.Playbook.dir(config, root)},
      {"LAGRANGE_REPO_ROOT", root},
      {"LAGRANGE_PRODUCT", config.release},
      {"ANSIBLE_PIPELINING", "True"},
      {"ANSIBLE_SSH_ARGS", "-oControlMaster=auto -oControlPersist=30m -oControlPath=/tmp/lgm-%C"}
    ]

    case runner.("uvx", args, cd: project, env: Engine.env(runner, env), stderr_to_stdout: true) do
      {_, 0} -> :ok
      {out, _} -> {:error, "molecule test -s #{name}", out}
    end
  end

  defp pin(config, root, name) do
    text = config.pin |> Path.expand(root) |> File.read!()

    case Regex.run(~r/^#{name}=(\S+)/m, text) do
      [_, version] -> version
      nil -> raise ArgumentError, "#{config.pin} names no #{name}"
    end
  end

  defp cmd(exe, args, opts) do
    System.cmd(System.find_executable(exe) || exe, args, opts)
  end
end
