defmodule Mix.Tasks.LagrangeGen.Prewarm.Lock do
  use Boundary, classify_to: LagrangeGen
  @example "mix lagrange_gen.prewarm.lock [--write]"
  @moduledoc """
  Resolves the prebuilt dependency lock the way the host does
  (`design/FR-179`): `lagrange_hosting`'s `prewarm-build.sh` runs in the pinned
  `elixir` image with `bubblewrap` installed, over
  `docker/sandbox-prewarm`. Without `--write` it exits 1 on a lock the build
  would rewrite, printing the lines it would change. With `--write` it copies
  the resolved lock back.

  ```bash
  #{@example}
  ```
  """
  @shortdoc "Checks or regenerates docker/sandbox-prewarm/mix.lock in the host's build"

  use Mix.Task

  @inputs "docker/sandbox-prewarm"
  @script Path.expand(
            "../../../../lagrange_hosting/priv/ansible/roles/sandbox_prewarm/files/prewarm-build.sh",
            __DIR__
          )
  @install "apt-get update -qq >/dev/null && apt-get install -y -qq bubblewrap >/dev/null 2>&1 && bash /prewarm-build.sh"

  @impl Mix.Task
  def run(argv) do
    {opts, _} = OptionParser.parse!(argv, strict: [write: :boolean])

    docker =
      System.find_executable("docker") ||
        Mix.raise("docker is required to resolve the prebuilt lock")

    lock(root(File.cwd!()), docker, opts[:write] == true)
  end

  @doc "Checks, or with `write?` rewrites, the lock under `root`, building with the container runtime `docker`."
  def lock(root, docker, write?) do
    resolved = Path.join(System.tmp_dir!(), "prewarm-lock-#{System.unique_integer([:positive])}")
    File.write!(resolved, "")
    File.chmod!(resolved, 0o666)

    try do
      {output, status} = build(root, docker, resolved)
      lock = File.read!(resolved)
      finish(write?, status, output, lock, Path.join([root, @inputs, "mix.lock"]))
    after
      File.rm(resolved)
    end
  end

  defp finish(_write, 0, _output, _lock, _path),
    do: Mix.shell().info("The prebuilt lock is current.")

  defp finish(true, _status, _output, lock, path) when lock != "" do
    File.write!(path, lock)
    Mix.shell().info("Wrote #{path}.")
  end

  defp finish(_write, _status, output, _lock, _path), do: Mix.raise(output)

  defp build(root, docker, resolved) do
    pin = pin(root)

    args = [
      "run",
      "--rm",
      "--security-opt",
      "seccomp=unconfined",
      "--security-opt",
      "apparmor=unconfined",
      "--cap-add",
      "SYS_ADMIN",
      "-v",
      "#{@script}:/prewarm-build.sh:ro",
      "-v",
      "#{resolved}:/resolved.lock",
      "-e",
      "MIX_EXS_BASE64=#{encoded(root, "mix.exs")}",
      "-e",
      "MIX_LOCK_BASE64=#{encoded(root, "mix.lock")}",
      "-e",
      "ERLANG=/usr/local/lib/erlang",
      "-e",
      "ELIXIR=/usr/local/lib/elixir",
      "-e",
      "DEST=/tmp/prewarm",
      "-e",
      "INPUTS=#{pin}",
      "-e",
      "RESOLVED_LOCK=/resolved.lock",
      "elixir:#{pin}",
      "sh",
      "-c",
      @install
    ]

    System.cmd(docker, args, stderr_to_stdout: true)
  end

  defp encoded(root, file),
    do: [root, @inputs, file] |> Path.join() |> File.read!() |> Base.encode64()

  defp pin(root) do
    toml = File.read!(Path.join(root, "mise.toml"))
    [_, pin] = Regex.run(~r/^elixir\s*=\s*"([^"]+)"/m, toml)
    pin
  end

  defp root(dir) do
    cond do
      File.exists?(Path.join(dir, "mise.toml")) -> dir
      dir == "/" -> Mix.raise("run from inside the repository")
      true -> root(Path.dirname(dir))
    end
  end
end
