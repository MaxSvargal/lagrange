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

defmodule Gatehouse.DocsRepo do
  @moduledoc "A git repository of agent docs with byte rows, on a lane branch cut from `main`, for the limit checks."

  alias Gatehouse.GitFixture

  @doc """
  A repository on `main` holding `files` and a `.gatehouse.exs` whose
  `docs:` section adds `docs` (Elixir source), committed, then checked out
  on `lane`.
  """
  def lane!(dir, files, docs \\ "") do
    GitFixture.repo!(
      dir,
      Map.merge(
        %{
          ".gatehouse.exs" => """
          [
            gates: [precommit: [:format, :doc_rules]],
            docs: [paths: ["CLAUDE.md", "docs/**/*.md"], bytes: "docs/bytes.ceiling"#{docs}],
            bookkeeping: [ratchets: [{"docs/bytes.ceiling", owner: "@ana", band: {10, 512}}]]
          ]
          """,
          "CLAUDE.md" => "Code must be formatted. (check: format)\n"
        },
        files
      )
    )

    GitFixture.git!(dir, ["checkout", "-q", "-b", "lane"])
    dir
  end

  @doc "A text of `n` bytes holding no rule."
  def sized(n), do: String.duplicate("x", n - 1) <> "\n"
end
