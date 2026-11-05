defmodule Gatehouse.GitFixture do
  @moduledoc "Git repositories under a test's `tmp_dir`, for the checks that compare a diff with a base ref."

  @author ["-c", "user.name=t", "-c", "user.email=t@t"]

  @doc "Writes `body` to `rel` under `dir`."
  def put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @doc "Runs git in `dir`, raising with its output on failure."
  def git!(dir, args) do
    case System.cmd("git", args, cd: dir, stderr_to_stdout: true) do
      {out, 0} -> out
      {out, status} -> raise "git #{Enum.join(args, " ")} exited #{status}: #{out}"
    end
  end

  @doc "A repository on `main` holding `files`, committed."
  def repo!(dir, files) do
    git!(dir, ["init", "-q", "-b", "main"])
    for {rel, body} <- files, do: put!(dir, rel, body)
    commit!(dir, "base")
  end

  @doc "Commits everything under `dir`."
  def commit!(dir, message) do
    git!(dir, ["add", "-A"])
    git!(dir, @author ++ ["commit", "-q", "--allow-empty", "-m", message])
    dir
  end
end
