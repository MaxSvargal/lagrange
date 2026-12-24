defmodule Gatehouse.Environment do
  @moduledoc """
  Tells a step the machine failed from a step the code failed
  (`testing/FR-1059`). A failed step's message holding a signature of a full
  disk, a read-only file system or an unreachable Docker daemon is
  `:environment` only when a probe confirms the cause as the step ends: free
  bytes under the run's floor or a failed write probe in `_build` and the temp
  directory, or a failing `docker info` or Docker volume probe
  (`testing/FR-1076`). A signature the probe does not
  confirm leaves the step failed. Mix's own report of a dependency missing
  from `deps/`, of unchecked dependencies or of an application file missing
  from the build is `:deps` as printed: the checkout lacks what the tree
  needs. `fingerprint/1` names the machine a gate
  ran on, so a loop reuses a red only where it was seen (`coding-loop/FR-526`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Config, Disk}

  @signatures [
    disk: ["no space left on device", "enospc", "edquot"],
    read_only: ["read-only file system", ":erofs"],
    docker: [
      "cannot connect to the docker daemon",
      "error during connect",
      "docker: command not found"
    ]
  ]
  @deps [
    ~r/^\s*\* \S+ \([^)\n]*\)[^\n]*\n\s+the dependency is not available/m,
    ~r/unchecked dependencies for environment/i,
    ~r/could not find application file/i
  ]
  @docker_timeout_ms 10_000

  @doc """
  The kind of environment failure `message` shows and a probe confirms, or
  `nil`. `opts`: `gate:` the run's kind, `root:` the checkout and `free:` the
  free-space reading `Gatehouse.Disk` takes.
  """
  @spec classify(String.t(), keyword()) :: :disk | :read_only | :docker | :deps | nil
  def classify(message, opts \\ []) do
    text = String.downcase(message)

    Enum.find_value(@signatures, fn {kind, phrases} ->
      (signed?(kind, phrases, text) and confirmed?(kind, opts)) && kind
    end) || if(Enum.any?(@deps, &Regex.match?(&1, message)), do: :deps)
  end

  # testing/FR-1076: a read-only file system beside a Docker signature is the
  # Docker VM's disk, and so is the line of `Gatehouse.DockerHealth`'s check.
  defp signed?(:docker, phrases, text) do
    Enum.any?(["the docker vm check failed" | phrases], &String.contains?(text, &1)) or
      (Enum.any?(@signatures[:read_only], &String.contains?(text, &1)) and
         Enum.any?(["docker:", "error response from daemon"], &String.contains?(text, &1)))
  end

  defp signed?(_kind, phrases, text), do: Enum.any?(phrases, &String.contains?(text, &1))

  defp confirmed?(:disk, opts) do
    root = Keyword.get_lazy(opts, :root, &Config.root/0)

    match?({:environment, :disk, _}, Disk.status(Keyword.get(opts, :gate), opts)) or
      write_probe(root) in [{:error, :enospc}, {:error, :edquot}]
  end

  defp confirmed?(:read_only, opts) do
    root = Keyword.get_lazy(opts, :root, &Config.root/0)
    write_probe(root) in [{:error, :erofs}, {:error, :eacces}]
  end

  defp confirmed?(:docker, _opts),
    do: not docker_up?() or not Gatehouse.DockerHealth.volume_ok?()

  @doc "Creates and removes one small file in `root`'s `_build` and the temp directory; the first error."
  @spec write_probe(Path.t()) :: :ok | {:error, atom()}
  def write_probe(root) do
    Enum.find_value(Disk.paths(root), :ok, fn dir ->
      file = Path.join(dir, ".gatehouse-probe-#{Gatehouse.TempPath.unique()}")

      with :ok <- File.mkdir_p(dir),
           :ok <- File.write(file, "x") do
        File.rm(file)
        nil
      else
        {:error, reason} -> {:error, reason}
      end
    end)
  end

  defp docker_up? do
    case Config.override(:docker) || System.find_executable("docker") do
      nil ->
        false

      docker ->
        task = Task.async(fn -> System.cmd(docker, ["info"], stderr_to_stdout: true) end)

        match?(
          {:ok, {_out, 0}},
          Task.yield(task, @docker_timeout_ms) || Task.shutdown(task, :brutal_kill)
        )
    end
  rescue
    _ -> false
  end

  # A file error names its path in quotes: `could not write to file "PATH": ...`,
  # `could not rename from "A" to "B": ...`.
  @build_race ~r{could not [^"\n]*"([^"\n]*/consolidated(?:/[^"\n]*)?)"}

  @doc """
  The path under a build's consolidated protocols that a file error in
  `message` names, or `nil`: the build race of `testing/FR-1230`, which
  another command over the same build causes and a second run does not meet.
  """
  @spec build_race(String.t()) :: String.t() | nil
  def build_race(message) do
    case Regex.run(@build_race, message, capture: :all_but_first) do
      [path] -> path
      nil -> nil
    end
  end

  @doc "The kind as a word for the table and the `environment:` line."
  @spec label(atom()) :: String.t()
  def label(:read_only), do: "read-only"
  def label(:build_race), do: "build race"
  def label(kind) when kind in [:load_red, :load_red_again], do: "load-red"
  def label(kind), do: Atom.to_string(kind)

  @doc "The way out of an environment failure of `kind`."
  @spec fix(atom()) :: String.t()
  def fix(:disk), do: "free space with `mix gatehouse.lanes.prune --dry-run`, then run again"

  def fix(:read_only),
    do: "make the checkout's `_build` and the temp directory writable, then run again"

  def fix(:build_race),
    do: "run again; another command over the same build moved its consolidated protocols"

  def fix(:heavy_run),
    do: "wait for the run holding the machine, or raise GATEHOUSE_HEAVY_WAIT_MS, then run again"

  def fix(:host),
    do:
      "run again once the host's memory and CPU pressure fall; the step ran out of time, not the code"

  def fix(:load_red_again),
    do: "run again once the host's load is under its budget; timeouts alone failed twice"

  def fix(:tool),
    do: "put the tool on PATH (`mise install` when mise.toml pins it), then run again"

  def fix(:deps),
    do: "run `mix deps.get` and `mix compile` where the step ran, then run again"

  def fix(_docker),
    do:
      "start Docker, then run again; if its VM disk is read-only, restart Docker Desktop " <>
        "or reset its disk image"

  @per_run ~w(LANE CHANGE TASK MODEL EFFORT RUN)

  @doc """
  A hash of what a gate run on this machine depends on besides the tree
  (`coding-loop/FR-526`): the OTP release, the Elixir version, the system
  architecture, the PATH (from `env` when it sets one), each PATH directory's
  modification time and entry count, and `env`, the `{name, value}` pairs the
  gate runs with, less the per-run names `LANE`, `CHANGE`, `TASK`, `MODEL`,
  `EFFORT` and `RUN`, bare or under `GATEHOUSE_`.
  """
  @spec fingerprint([{String.t(), String.t()}]) :: String.t()
  def fingerprint(env) do
    path = List.keyfind(env, "PATH", 0, {"PATH", System.get_env("PATH", "")}) |> elem(1)

    dirs =
      for dir <- String.split(path, ":", trim: true) do
        case {File.stat(dir, time: :posix), File.ls(dir)} do
          {{:ok, stat}, {:ok, names}} -> {dir, stat.mtime, length(names)}
          _ -> {dir, nil, nil}
        end
      end

    kept =
      env
      |> Enum.reject(fn {name, _} ->
        String.replace_prefix(name, "GATEHOUSE_", "") in @per_run
      end)
      |> Enum.sort()

    {System.otp_release(), System.version(), :erlang.system_info(:system_architecture), path,
     dirs, kept}
    |> :erlang.term_to_binary()
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
    |> binary_part(0, 16)
  end
end
