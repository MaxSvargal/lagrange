defmodule LagrangeHost.Molecule do
  @moduledoc """
  Runs a Molecule scenario against a systemd container, as `host.rehearse SCENARIO`
  (`deployment/FR-079`). The scenario is the product's `ops/ansible/molecule/NAME`, this
  package's, or that of another package keeping roles (`deployment/FR-095`); the image is
  built from the package's `Dockerfile.molecule` when missing.
  """

  @image "lagrange-molecule-host"
  @user "lima"
  @heavy_run Gatehouse.HeavyRun

  @type runner :: (String.t(), [String.t()], keyword() -> {String.t(), non_neg_integer()})

  @doc "The directory holding scenario `name`: the product's first, then this package's, then the others'."
  @spec scenario(LagrangeHost.config(), Path.t(), String.t()) ::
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
  @spec scenarios(LagrangeHost.config(), Path.t()) :: [String.t()]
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
  Runs `name` and returns `:ok` or `{:error, step, output}`. `opts`: `:runner` (default
  `System.cmd/3`), `:state` (where the ssh key lives), `:port` (default: one Docker picks).
  Each run has a container of its own and removes only that one (`deployment/FR-098/S4`).
  A real run waits its turn on the machine, where Gatehouse is loaded (`testing/FR-935`).
  """
  @spec run(LagrangeHost.config(), Path.t(), String.t(), keyword()) ::
          :ok | {:error, String.t(), String.t()}
  def run(config, root, name, opts \\ []) do
    {:ok, project} = scenario(config, root, name) |> scenario_or_raise(config, root, name)

    if Keyword.has_key?(opts, :runner) do
      converge(config, root, name, project, opts)
    else
      in_turn("molecule " <> name, fn -> converge(config, root, name, project, opts) end)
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
           :ok <- image(runner, key),
           :ok <- step(runner, "container", "docker", container(container, opts[:port]), [], []),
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

  defp image(runner, key) do
    case runner.("docker", ["image", "inspect", @image], stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      _ ->
        dockerfile = Path.join(LagrangeHost.priv(), "molecule/Dockerfile.molecule")
        pub = File.read!(key <> ".pub") |> String.trim()

        args = ["build", "-f", dockerfile, "--build-arg", "PUBKEY=" <> pub, "-t", @image, "."]

        case runner.("docker", args, cd: Path.dirname(dockerfile), stderr_to_stdout: true) do
          {_, 0} -> :ok
          {out, _} -> {:error, "image", out}
        end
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

  defp container(name, port) do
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
      @image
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
      {"LAGRANGE_PRODUCT", config.release}
    ]

    case runner.("uvx", args, cd: project, env: env, stderr_to_stdout: true) do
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
