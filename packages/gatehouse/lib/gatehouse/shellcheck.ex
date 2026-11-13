defmodule Gatehouse.Shellcheck do
  @moduledoc """
  The `shellcheck` step (`testing/FR-1133`): `shellcheck -S warning` on the
  scripts the planner names, or on every tracked `.sh` file and extension-less
  file with a shell shebang when it names none. The local binary runs it, else the `koalaman/shellcheck:stable`
  image when Docker answers; with neither the step fails with how to
  install it.
  """

  alias Gatehouse.Config

  @image "koalaman/shellcheck:stable"
  @shebang ~r{\A#![ \t]*(?:\S*/)?(?:env[ \t]+(?:-\S+[ \t]+)?)?(?:ba|da|k)?sh(?:[ \t]|\r?\n|\z)}
  @args ["-S", "warning", "-x", "-f", "gcc"]

  @doc "Runs shellcheck under `root` on `argv`'s scripts, or on every tracked one when `argv` is empty."
  @spec run(Path.t(), [String.t()]) :: :ok | {:error, String.t()}
  def run(root, argv) do
    case scripts(root, argv) do
      [] -> Mix.shell().info("shellcheck: no shell scripts to check")
      files -> check(root, files, runner())
    end
  end

  defp scripts(_root, [_ | _] = argv), do: argv

  defp scripts(root, []) do
    {out, 0} = System.cmd(Config.override(:git) || "git", ~w(ls-files -z), cd: root)

    out
    |> String.split(<<0>>, trim: true)
    |> Enum.filter(fn path ->
      String.ends_with?(path, ".sh") or
        (Path.extname(path) == "" and shebang?(File.read(Path.join(root, path))))
    end)
  end

  @doc "Whether a file read as `{:ok, text}` starts with an `sh`, `bash`, `dash` or `ksh` shebang."
  @spec shebang?({:ok, binary()} | {:error, term()}) :: boolean()
  def shebang?({:ok, text}), do: Regex.match?(@shebang, text)
  def shebang?(_error), do: false

  defp runner do
    cond do
      binary = executable(Config.override(:shellcheck) || System.find_executable("shellcheck")) ->
        {:binary, binary}

      docker?() ->
        {:docker, executable(Config.override(:docker) || System.find_executable("docker"))}

      true ->
        nil
    end
  end

  defp executable(path) when is_binary(path), do: if(File.exists?(path), do: path)
  defp executable(_path), do: nil

  defp docker? do
    case executable(Config.override(:docker) || System.find_executable("docker")) do
      nil -> false
      docker -> match?({_, 0}, System.cmd(docker, ["info"], stderr_to_stdout: true))
    end
  end

  defp check(_root, _files, nil),
    do:
      {:error,
       "shellcheck: neither shellcheck nor a running Docker daemon is available; " <>
         "install it (`brew install shellcheck`, `apt-get install shellcheck`) or start Docker"}

  defp check(root, files, {:binary, binary}),
    do: report(System.cmd(binary, @args ++ files, cd: root, stderr_to_stdout: true), files)

  defp check(root, files, {:docker, docker}) do
    argv = ["run", "--rm", "-v", "#{root}:/mnt", "-w", "/mnt", @image] ++ @args ++ files
    report(System.cmd(docker, argv, cd: root, stderr_to_stdout: true), files)
  end

  defp report({_out, 0}, files),
    do: Mix.shell().info("shellcheck: #{length(files)} scripts clean")

  defp report({out, _status}, _files), do: {:error, "shellcheck:\n" <> String.trim_trailing(out)}
end
