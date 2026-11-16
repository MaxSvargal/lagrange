defmodule Gatehouse.Environment do
  @moduledoc """
  Tells a step the machine failed from a step the code failed
  (`testing/FR-1059`). A failed step's message holding a signature of a full
  disk, a read-only file system or an unreachable Docker daemon is
  `:environment` only when a probe confirms the cause as the step ends: free
  bytes under the run's floor or a failed write probe in `_build` and the temp
  directory, or a failing `docker info`. A signature the probe does not
  confirm leaves the step failed.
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
  @docker_timeout_ms 10_000

  @doc """
  The kind of environment failure `message` shows and a probe confirms, or
  `nil`. `opts`: `gate:` the run's kind, `root:` the checkout and `free:` the
  free-space reading `Gatehouse.Disk` takes.
  """
  @spec classify(String.t(), keyword()) :: :disk | :read_only | :docker | nil
  def classify(message, opts \\ []) do
    text = String.downcase(message)

    Enum.find_value(@signatures, fn {kind, phrases} ->
      (Enum.any?(phrases, &String.contains?(text, &1)) and confirmed?(kind, opts)) && kind
    end)
  end

  defp confirmed?(:disk, opts) do
    root = Keyword.get_lazy(opts, :root, &Config.root/0)

    match?({:environment, :disk, _}, Disk.status(Keyword.get(opts, :gate), opts)) or
      write_probe(root) in [{:error, :enospc}, {:error, :edquot}]
  end

  defp confirmed?(:read_only, opts) do
    root = Keyword.get_lazy(opts, :root, &Config.root/0)
    write_probe(root) in [{:error, :erofs}, {:error, :eacces}]
  end

  defp confirmed?(:docker, _opts), do: not docker_up?()

  @doc "Creates and removes one small file in `root`'s `_build` and the temp directory; the first error."
  @spec write_probe(Path.t()) :: :ok | {:error, atom()}
  def write_probe(root) do
    Enum.find_value(Disk.paths(root), :ok, fn dir ->
      file = Path.join(dir, ".gatehouse-probe-#{System.unique_integer([:positive])}")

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

  def fix(_docker), do: "start Docker, then run again"
end
