defmodule Mix.Tasks.Gatehouse.Ci.Install do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Links lagrange-ci into ~/.local/bin"
  @moduledoc """
  Links `lagrange-ci` into `~/.local/bin`, or the `--bin` directory, to
  `priv/bin/lagrange-ci` of this checkout's gatehouse, its symlinks resolved
  (`testing/FR-1457`). An older link is replaced; a file that is not a link
  is kept and the task refuses, naming it. Run it from the main checkout, so
  the link outlives a lane's worktree.

      mix gatehouse.ci.install [--bin DIR]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} = OptionParser.parse!(argv, strict: [bin: :string])
    bin = Path.expand(opts[:bin] || Path.join(System.user_home!(), ".local/bin"))
    source = resolve(script())
    link = Path.join(bin, "lagrange-ci")

    unless File.regular?(source), do: Mix.raise("gatehouse.ci.install: #{source} is missing")

    File.mkdir_p!(bin)

    case File.lstat(link) do
      {:ok, %{type: :symlink}} ->
        File.rm!(link)

      {:ok, _other} ->
        Mix.raise("gatehouse.ci.install: #{link} is not a link; it is kept as it is")

      {:error, _} ->
        :ok
    end

    File.ln_s!(source, link)
    Mix.shell().info("gatehouse.ci.install: #{link} -> #{source}")
  end

  defp script do
    priv = :code.priv_dir(:gatehouse)

    if is_list(priv),
      do: Path.join(to_string(priv), "bin/lagrange-ci"),
      else: Path.expand("../../../priv/bin/lagrange-ci", __DIR__)
  end

  # The script's path with every symlink of its directory resolved, as the
  # `_build` priv link of the checkout points into `packages/gatehouse/priv`.
  defp resolve(path) do
    case System.cmd("pwd", ["-P"], cd: Path.dirname(path), stderr_to_stdout: true) do
      {dir, 0} -> Path.join(String.trim(dir), Path.basename(path))
      _ -> path
    end
  rescue
    _ -> path
  end
end
