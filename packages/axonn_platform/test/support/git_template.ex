defmodule Axonn.TestSupport.GitTemplate do
  @moduledoc """
  A git repository built once per test module and copied into each test's
  directory (`testing/FR-052`): `template!/2` in `setup_all`, `copy!/2` in
  `setup`. The copy is copy-on-write where the file system has it.
  """

  import ExUnit.Callbacks, only: [on_exit: 1]

  @env [
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"},
    {"GIT_CONFIG_NOSYSTEM", "1"}
  ]

  @doc """
  A repository on `main` holding one commit of `files` (path => contents) by
  the platform's author, under a directory removed when the module ends.
  """
  @spec template!(String.t(), %{optional(Path.t()) => iodata()}, keyword()) :: Path.t()
  def template!(name, files, opts \\ []) do
    root =
      Path.join([
        System.tmp_dir!(),
        "axonn-git-template",
        "#{name}-#{System.unique_integer([:positive])}"
      ])

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf(root) end)

    for {path, contents} <- files do
      full = Path.join(root, path)
      File.mkdir_p!(Path.dirname(full))
      File.write!(full, contents)
    end

    git!(root, ["init", "-q", "--initial-branch", Keyword.get(opts, :branch, "main")])
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "--allow-empty", "-m", Keyword.get(opts, :message, "Template")])
    root
  end

  @doc "Copies `template` into `dest` (created when missing) and returns `dest`."
  @spec copy!(Path.t(), Path.t()) :: Path.t()
  def copy!(template, dest) do
    File.mkdir_p!(dest)

    case System.cmd("cp", cp_args(template, dest), stderr_to_stdout: true) do
      {_, 0} -> dest
      _ -> fallback(template, dest)
    end
  end

  defp cp_args(template, dest) do
    case :os.type() do
      {:unix, :darwin} -> ["-Rc", Path.join(template, "."), dest]
      _ -> ["-R", "--reflink=auto", Path.join(template, "."), dest]
    end
  end

  defp fallback(template, dest) do
    File.cp_r!(template, dest)
    dest
  end

  @doc "Runs git in `root` as the platform's author, with the host's configuration off."
  @spec git!(Path.t(), [String.t()]) :: String.t()
  def git!(root, args) do
    author = Axonn.Storage.Author.platform()

    identity = [
      {"GIT_AUTHOR_NAME", author.name},
      {"GIT_AUTHOR_EMAIL", author.email},
      {"GIT_COMMITTER_NAME", author.name},
      {"GIT_COMMITTER_EMAIL", author.email}
    ]

    case System.cmd("git", args, cd: root, env: @env ++ identity, stderr_to_stdout: true) do
      {out, 0} -> out
      {out, status} -> raise "git #{Enum.join(args, " ")} exited #{status} in #{root}: #{out}"
    end
  end
end
