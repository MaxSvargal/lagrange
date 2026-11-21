defmodule Gatehouse.PackageSurface.ApiWildcardTest do
  @moduledoc """
  `platform/FR-156/S1` -- a later drop under the wildcard needs its own name.
  `platform/FR-156/S2` -- the wildcard's own commit passes.
  """
  # protects: platform/FR-156
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface.Api

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @today ~D[2026-11-05]
  @glob "## Unreleased\n\n### Breaking\n\n- `pkg/*`: untagged is internal (`state-the-public-surface`).\n"

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp git!(root, args) do
    {out, 0} =
      System.cmd(
        "git",
        ["-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false" | args],
        cd: root,
        stderr_to_stdout: true
      )

    out
  end

  defp runner(pkg, funs) do
    write(pkg, "lib/pkg/runner.ex", """
    defmodule Pkg.Runner do
      @moduledoc "Runs."
      @moduledoc tier: :public
    #{Enum.map_join(funs, "\n", &"  def #{&1}, do: :ok")}
    end
    """)

    write(pkg, "api.snapshot", Api.render(pkg))
  end

  defp commit!(root, message) do
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", message])
  end

  # B holds R1, R2, R3; C drops R1 and R2 and adds the `pkg/*` entry.
  defp fixture(root) do
    pkg = Path.join(root, "packages/pkg")
    git!(root, ["init", "-b", "main", "-q"])
    runner(pkg, ~w(keep r_one r_two r_three))
    write(pkg, "CHANGELOG.md", "## Unreleased\n\n- Started.\n")
    commit!(root, "B")
    before = Api.rows(pkg)

    runner(pkg, ~w(keep r_three))
    write(pkg, "CHANGELOG.md", @glob)
    {pkg, before}
  end

  @tag scenario: "platform/FR-156/S1"
  test "a later drop under the wildcard needs its own name", %{tmp_dir: root} do
    {pkg, before} = fixture(root)
    commit!(root, "C")

    runner(pkg, ~w(keep))

    assert [unnamed, abrupt] = Api.problems(pkg, before, :api, @today)
    assert unnamed =~ "Pkg.Runner.r_three/0"
    assert unnamed =~ "### Breaking"
    assert abrupt =~ "Pkg.Runner.r_three/0"

    assert [unnamed, _abrupt] = Api.problems(pkg, :head, :api, @today)
    assert unnamed =~ "Pkg.Runner.r_three/0"
  end

  @tag scenario: "platform/FR-156/S2"
  test "the wildcard's own commit passes", %{tmp_dir: root} do
    {pkg, before} = fixture(root)

    assert Api.problems(pkg, :head, :api, @today) == []
    assert Api.problems(pkg, before, :api, @today) == []

    commit!(root, "C")
    assert Api.problems(pkg, :head, :api, @today) == []
    assert Api.problems(pkg, before, :api, @today) == []
  end
end
