# protects: gates/FR-066 - a non-trunk push checks each pushed tree once and retries a bare failure once.
# protects: testing/FR-9183 a push to a GitHub remote runs no check.
defmodule Gatehouse.GithooksPrePushTreeTest do
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture, only: [git!: 2, put!: 3, repo!: 2, commit!: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @hook Path.expand("../../priv/githooks/pre-push", __DIR__)
  @zero String.duplicate("0", 40)

  setup %{tmp_dir: root} do
    repo = Path.join(root, "repo")
    File.mkdir_p!(repo)
    repo!(repo, %{".gatehouse.exs" => "[]\n", ".gitignore" => "_build/\n", "a.txt" => "a\n"})
    put!(repo, "a.txt", "lane\n")
    commit!(repo, "lane")
    head = repo |> git!(["rev-parse", "HEAD"]) |> String.trim()
    tree = repo |> git!(["rev-parse", "HEAD^{tree}"]) |> String.trim()
    %{root: root, repo: repo, head: head, tree: tree}
  end

  # A `mix` that records each call in `calls`, answers `gatehouse.passed`
  # with this build's task over a check whose build is `build-1`, and
  # answers `openspec.check` with the next of `checks`, `{exit, output}`.
  defp hook(
         %{root: root, repo: repo, head: head},
         checks,
         {url, ref} \\ {"url", "refs/heads/lane"}
       ) do
    bin = Path.join(root, "bin")
    calls = Path.join(root, "calls")
    File.write!(calls, "")
    File.rm(Path.join(root, "runs"))
    check = Path.join(root, "check.exs")

    File.write!(check, """
    defmodule Mix.Tasks.Openspec.Check do
      use Mix.Task
      def run(_argv), do: :ok
      def build, do: "build-1"
    end
    """)

    for {{code, output}, n} <- Enum.with_index(checks, 1) do
      put!(root, "check.#{n}", "#{output}")
      put!(root, "check.#{n}.exit", "#{code}")
    end

    paths = Gatehouse.GitFixture.pa_args()

    passed =
      "Application.ensure_all_started(:mix); Code.require_file(#{inspect(check)}); " <>
        "Mix.Tasks.Gatehouse.Passed.run(System.argv())"

    put!(bin, "mix", """
    #!/bin/sh
    echo "$*" >> '#{calls}'
    if [ "$1" = gatehouse.passed ]; then
      shift
      exec '#{System.find_executable("elixir")}' #{paths} -e '#{passed}' -- "$@"
    fi
    echo x >> '#{root}/runs'
    n=$(wc -l < '#{root}/runs' | tr -d ' ')
    cat '#{root}'/check.$n
    exit $(cat '#{root}'/check.$n.exit)
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    stdin = Path.join(root, "stdin")
    File.write!(stdin, "#{ref} #{head} #{ref} #{@zero}\n")

    {out, status} =
      System.cmd("sh", ["-c", "sh #{@hook} origin #{url} < #{stdin}"],
        cd: repo,
        env: [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"MIX_ENV", nil}],
        stderr_to_stdout: true
      )

    {status, out, calls |> File.read!() |> String.split("\n", trim: true)}
  end

  @tag scenario: "gates/FR-066/S1"
  test "a pushed tree with a green verdict of this build is not checked", ctx do
    put!(ctx.repo, "a.txt", "another working tree\n")

    :ok =
      Gatehouse.Verdicts.record(ctx.repo, %{
        tree: ctx.tree,
        gate: "openspec.check",
        status: "ok",
        source: "build-1"
      })

    at = Gatehouse.Verdicts.fetch(ctx.repo, ctx.tree, "openspec.check")["at"]

    assert {0, out, calls} = hook(ctx, [{1, ""}])

    assert out =~
             "pre-push: openspec.check passed on tree #{String.slice(ctx.tree, 0, 12)} (verdict #{at}), not rerun"

    assert calls == ["gatehouse.passed openspec.check #{ctx.head}"]
  end

  @tag scenario: "gates/FR-066/S1"
  test "a verdict of another check build does not stand", ctx do
    :ok =
      Gatehouse.Verdicts.record(ctx.repo, %{
        tree: ctx.tree,
        gate: "openspec.check",
        status: "ok",
        source: "build-0"
      })

    assert {0, out, calls} = hook(ctx, [{0, ""}])

    assert out =~ "no green openspec.check verdict for tree #{String.slice(ctx.tree, 0, 12)}"
    assert calls == ["gatehouse.passed openspec.check #{ctx.head}", "openspec.check"]
  end

  @tag scenario: "gates/FR-066/S2"
  test "a check that exits with no finding is run once more", ctx do
    assert {0, out, calls} = hook(ctx, [{137, ""}, {0, ""}])

    assert out =~ "pre-push: openspec.check exited 137 with no finding; retrying once"

    assert calls == [
             "gatehouse.passed openspec.check #{ctx.head}",
             "openspec.check",
             "openspec.check"
           ]
  end

  @tag scenario: "gates/FR-066/S2"
  test "a second bare failure fails the push naming both exits", ctx do
    assert {1, out, calls} = hook(ctx, [{137, ""}, {1, ""}])

    assert out =~ "pre-push: openspec.check exited 137, then 1"
    assert length(calls) == 3
  end

  @tag scenario: "gates/FR-066/S3"
  test "a check that printed a finding fails the push after one run", ctx do
    finding = "\nspec_refs failed:\n  openspec/specs/x.md: names no requirement\n"

    assert {1, out, calls} = hook(ctx, [{1, finding}, {0, ""}])

    assert out =~ "openspec/specs/x.md: names no requirement"
    refute out =~ "retrying once"
    assert calls == ["gatehouse.passed openspec.check #{ctx.head}", "openspec.check"]
  end

  @tag scenario: "testing/FR-9183/S1"
  test "a push of main to a GitHub remote runs no check", ctx do
    push = {"git@github.com:org/repo.git", "refs/heads/main"}
    assert {0, out, []} = hook(ctx, [{1, ""}], push)
    assert out =~ "is a GitHub remote; no check runs"

    assert {_, _, ["gatehouse.passed precommit " <> _ | _]} =
             hook(ctx, [{1, ""}], {"/srv/git/repo.git", "refs/heads/main"})
  end
end
