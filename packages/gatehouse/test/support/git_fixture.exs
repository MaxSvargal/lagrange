defmodule Gatehouse.GitFixture do
  @moduledoc "Git repositories under a test's `tmp_dir`, for the checks that compare a diff with a base ref."

  @author ["-c", "user.name=t", "-c", "user.email=t@t"]

  @doc "Writes `body` to `rel` under `dir`."
  def put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @doc "This VM's code path as `-pa` arguments of a `/bin/sh` command line, each path quoted."
  def pa_args do
    Enum.map_join(:code.get_path(), " ", fn path ->
      "-pa '" <> String.replace(to_string(path), "'", "'\\''") <> "'"
    end)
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

defmodule Gatehouse.LockFixture do
  @moduledoc "Projects whose `mix.lock` pins a git dependency checked out under `deps/`, for the tests that read a lock."

  alias Gatehouse.GitFixture

  @x "test/app/x_test.exs"
  @y "test/app/y_test.exs"

  @dep %{
    "mix.exs" => "defmodule Dep.MixProject do\nend\n",
    "lib/dep/a.ex" => "defmodule Dep.A do\n  def go, do: 1\nend\n",
    "lib/dep/b.ex" => "defmodule Dep.B do\n  def go, do: 1\nend\n"
  }

  @a_moves %{"lib/dep/a.ex" => "defmodule Dep.A do\n  def go, do: 2\nend\n"}

  @doc "The test file reaching `Dep.A` through the app, and the one naming only `Dep.B`."
  def x, do: @x
  def y, do: @y

  @doc "The `.gatehouse.exs` of a fixture, with `extra` before its store."
  def settings(extra \\ "") do
    """
    [
      tests: [
        sources: ["lib/**/*.ex", "apps/*/lib/**/*.ex"],
        tests: ["test/**/*_test.exs", "apps/*/test/**/*_test.exs"],
        #{extra}store: "p-test-passes"
      ]
    ]
    """
  end

  @doc """
  A dependency repository at `dir` holding `Dep.A` and `Dep.B` and `files`,
  then a second commit writing `changes` and a README: `{old, new}` revisions.
  """
  def dep!(dir, files \\ %{}, changes \\ @a_moves) do
    File.mkdir_p!(dir)
    GitFixture.repo!(dir, Map.merge(@dep, files))
    old = head(dir)
    for {rel, body} <- Map.put(changes, "README.md", "dep\n"), do: GitFixture.put!(dir, rel, body)
    GitFixture.commit!(dir, "dep moves")
    {old, head(dir)}
  end

  @doc "The body of a `mix.lock` holding `entries`."
  def lock(entries) do
    body = Enum.map_join(entries, ",\n", fn {name, entry} -> ~s(  "#{name}": #{entry}) end)
    "%{\n" <> body <> "\n}\n"
  end

  def git_entry(rev), do: ~s|{:git, "https://example.com/dep.git", "#{rev}", []}|

  def hex_entry(version),
    do: ~s|{:hex, :jason, "#{version}", "00", [:mix], [], "hexpm", "00"}|

  def head(dir), do: dir |> GitFixture.git!(["rev-parse", "HEAD"]) |> String.trim()

  @doc """
  A project at `root` whose app module references `Dep.A`, pinned at the
  dependency's old revision: `{old, new}`.
  """
  def single!(root, extra \\ "", files \\ %{}, changes \\ @a_moves) do
    {old, new} = dep!(Path.join(root, "deps/dep"), files, changes)

    GitFixture.repo!(root, %{
      ".gitignore" => "deps/\n",
      ".gatehouse.exs" => settings(extra),
      "mix.exs" => "defmodule App.MixProject do\n  defp deps, do: [{:dep, git: \"x\"}]\nend\n",
      "mix.lock" => lock(dep: git_entry(old)),
      "lib/app/x.ex" => "defmodule App.X do\n  def go, do: Dep.A.go()\nend\n",
      @x => "defmodule App.XTest do\n  use ExUnit.Case\n  test \"x\", do: App.X.go()\nend\n",
      @y => "defmodule App.YTest do\n  use ExUnit.Case\n  test \"y\", do: Dep.B.go()\nend\n"
    })

    {old, new}
  end

  @doc """
  Three apps pinned at `old_rev`: `one` depends on the git dependency and,
  through its sibling `two`, on `jason`; `three` on neither.
  """
  def umbrella!(root, old_rev) do
    GitFixture.repo!(root, %{
      ".gitignore" => "deps/\n",
      ".gatehouse.exs" => settings("app_depth: 2, "),
      "mix.exs" => "defmodule Root.MixProject do\nend\n",
      "mix.lock" => lock(dep: git_entry(old_rev), jason: hex_entry("1.0.0")),
      "apps/one/mix.exs" =>
        "defmodule One.MixProject do\n  defp deps, do: [{:two, in_umbrella: true}, {:dep, git: \"x\"}]\nend\n",
      "apps/two/mix.exs" =>
        "defmodule Two.MixProject do\n  def project, do: [app: :two, deps: [{:jason, \"~> 1.0\"}]]\nend\n",
      "apps/three/mix.exs" => "defmodule Three.MixProject do\nend\n",
      "apps/one/test/one_test.exs" => "defmodule OneTest do\n  use ExUnit.Case\nend\n",
      "apps/two/test/two_test.exs" => "defmodule TwoTest do\n  use ExUnit.Case\nend\n",
      "apps/three/test/three_test.exs" => "defmodule ThreeTest do\n  use ExUnit.Case\nend\n"
    })
  end

  @doc "The lines `Mix.shell()` printed to this process."
  def lines do
    receive do
      {:mix_shell, :info, [line]} -> [line | lines()]
    after
      0 -> []
    end
  end
end
