defmodule Gatehouse.ApiWindowTest do
  @moduledoc """
  `platform/FR-101/S1` -- an abrupt removal fails, naming the row.
  `platform/FR-101/S2` -- a removal an upgrader covers passes.
  `platform/FR-101/S3` -- the window opens at the later of 30 days and the
  `Removed after` date.
  """
  # protects: platform/FR-101
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface.Api

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @today ~D[2026-11-05]
  @breaking "## Unreleased\n\n### Breaking\n\n- `Pkg.Runner.stop/0` is gone.\n"

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit!(root, date) do
    env = [{"GIT_AUTHOR_DATE", "#{date}T12:00:00Z"}, {"GIT_COMMITTER_DATE", "#{date}T12:00:00Z"}]
    git = ["-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false"]
    {_, 0} = System.cmd("git", git ++ ["add", "-A"], cd: root, env: env)
    {_, 0} = System.cmd("git", git ++ ["commit", "-q", "-m", date], cd: root, env: env)
  end

  defp runner(pkg, body) do
    write(pkg, "lib/pkg/runner.ex", """
    defmodule Pkg.Runner do
      @moduledoc "Runs."
      @moduledoc tier: :public
      def run, do: :ok
    #{body}
    end
    """)

    write(pkg, "api.snapshot", Api.render(pkg))
  end

  @deprecated_stop """
    @deprecated "Use run/0 instead. Removed after 2026-10-20."
    def stop, do: :ok
  """

  defp deprecated_stop(date) do
    """
      @deprecated "Use run/0 instead. Removed after #{date}."
      def stop, do: :ok
    """
  end

  defp fixture(root, stop, since) do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    pkg = Path.join(root, "packages/pkg")
    runner(pkg, stop)
    write(pkg, "CHANGELOG.md", "## Unreleased\n\n- Started.\n")
    commit!(root, since)
    runner(pkg, "")
    write(pkg, "CHANGELOG.md", @breaking)
    pkg
  end

  @tag scenario: "platform/FR-101/S1"
  test "a row removed with no upgrader and no 30-day-old deprecation fails", %{tmp_dir: root} do
    pkg = fixture(root, "  def stop, do: :ok", "2026-09-01")

    assert [abrupt] = Api.problems(pkg, :head, :api, @today)
    assert abrupt =~ "fun Pkg.Runner.stop/0"
    assert abrupt =~ "30 days"
  end

  @tag scenario: "platform/FR-101/S1"
  test "a deprecation younger than 30 days does not open the window", %{tmp_dir: root} do
    pkg = fixture(root, @deprecated_stop, "2026-10-20")

    assert [abrupt] = Api.problems(pkg, :head, :api, @today)
    assert abrupt =~ "fun Pkg.Runner.stop/0"
  end

  @tag subject: "platform/FR-101/a-30-day-old-deprecation-opens-the-window"
  test "a deprecation carried 30 days lets the row go", %{tmp_dir: root} do
    pkg = fixture(root, @deprecated_stop, "2026-10-01")

    assert Api.problems(pkg, :head, :api, @today) == []
  end

  @tag scenario: "platform/FR-101/S3"
  test "a Removed after date before the 30 days end leaves the window at 30 days",
       %{tmp_dir: root} do
    pkg = fixture(root, deprecated_stop("2026-10-25"), "2026-10-20")

    assert [abrupt] = Api.problems(pkg, :head, :api, ~D[2026-11-05])
    assert abrupt =~ "fun Pkg.Runner.stop/0"
    assert Api.problems(pkg, :head, :api, ~D[2026-11-19]) == []
  end

  @tag scenario: "platform/FR-101/S3"
  test "a Removed after date past the 30 days holds the row until it passes",
       %{tmp_dir: root} do
    pkg = fixture(root, deprecated_stop("2026-12-31"), "2026-09-01")

    assert [abrupt] = Api.problems(pkg, :head, :api, ~D[2026-11-05])
    assert abrupt =~ "fun Pkg.Runner.stop/0"
    assert abrupt =~ "Removed after"
    assert [_] = Api.problems(pkg, :head, :api, ~D[2026-12-31])
    assert Api.problems(pkg, :head, :api, ~D[2027-01-01]) == []
  end

  @tag subject: "platform/FR-101/a-later-promise-holds"
  test "a Removed after date moved later since the deprecation holds the row",
       %{tmp_dir: root} do
    pkg = fixture(root, deprecated_stop("2026-10-01"), "2026-09-01")
    runner(pkg, deprecated_stop("2026-12-31"))
    write(pkg, "CHANGELOG.md", "## Unreleased\n\n- Started.\n")
    commit!(root, "2026-10-15")
    runner(pkg, "")
    write(pkg, "CHANGELOG.md", @breaking)

    assert [abrupt] = Api.problems(pkg, :head, :api, ~D[2026-11-05])
    assert abrupt =~ "fun Pkg.Runner.stop/0"
  end

  @tag scenario: "platform/FR-101/S2"
  test "a row an upgrader covers may go", %{tmp_dir: root} do
    pkg = fixture(root, "  def stop, do: :ok", "2026-11-04")

    write(root, "packages/other/lib/mix/tasks/other.upgrade.ex", """
    defmodule Mix.Tasks.Other.Upgrade do
      @moduledoc "Upgrades."
      def steps, do: [{"abc123", &Function.identity/1, covers: ["fun Pkg.Runner.stop/0"]}]
    end
    """)

    assert Api.problems(pkg, :head, :api, @today) == []
  end
end
