defmodule Gatehouse.PackageSurfaceBaseTest do
  @moduledoc """
  `testing/FR-1249` -- a baseline step fails a lane only on findings the
  diff introduces; a finding that also holds at the base is a base note.
  """
  # Sync: app_env -- the `:base` override names the fixture's base branch.
  use ExUnit.Case, async: false

  alias Gatehouse.{Config, PackageSurface}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @app "defmodule App do\n  def go, do: Pkg.used()\nend\n"

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp git(root, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | args],
        cd: root,
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  # A repository whose `main` holds `pkg` with `lib` and `baseline`, and a
  # branch `lane` that applies `lane` (path => text) in a second commit.
  defp project(root, %{lib: lib, baseline: baseline, lane: lane}) do
    write(
      root,
      ".gatehouse.exs",
      ~s([package_surface: [packages: "packages/*", consumers: ["packages/*"]]]\n)
    )

    write(root, ".gitignore", "_build/\n")
    write(root, "packages/pkg/mix.exs", "defmodule Pkg.MixProject do\nend\n")
    write(root, "packages/pkg/lib/pkg.ex", lib)
    write(root, "packages/pkg/surface.baseline", baseline)
    write(root, "packages/pkg/options.ceiling", "options 0\n")
    write(root, "packages/app/mix.exs", "defmodule App.MixProject do\nend\n")
    write(root, "packages/app/lib/app.ex", @app)

    for args <- [~w(init -q -b main), ~w(add -A), ~w(commit -q -m base)], do: git(root, args)

    git(root, ~w(switch -q -c lane))
    Enum.each(lane, fn {rel, text} -> write(root, rel, text) end)
    git(root, ~w(add -A))
    git(root, ~w(commit -q --allow-empty -m lane))
    root
  end

  # The step's outcome and what it printed, in order.
  defp run(root) do
    outcome = Config.with_override(:base, "main", fn -> PackageSurface.main([], root) end)
    {outcome, drain([]) |> Enum.reverse() |> Enum.join("\n")}
  end

  defp drain(acc) do
    receive do
      {:mix_shell, :info, [message]} -> drain([message | acc])
    after
      0 -> acc
    end
  end

  @tag scenario: "testing/FR-1249/S1"
  test "a stale row the base already had is a note, and the step passes", %{tmp_dir: tmp} do
    root =
      project(tmp, %{
        lib: "defmodule Pkg do\n  def used, do: :ok\nend\n",
        baseline: "dead Pkg.gone/0\n",
        lane: %{"packages/app/lib/more.ex" => "defmodule App.More do\nend\n"}
      })

    {outcome, output} = run(root)

    assert outcome == :ok
    assert output =~ "base note"
    assert output =~ "dead Pkg.gone/0"
    assert output =~ "mix gatehouse.surface --write"
  end

  @tag scenario: "testing/FR-1249/S2"
  test "a row the diff makes stale fails naming the row and its caller", %{tmp_dir: tmp} do
    # `dead` is the row class of an export nothing calls.
    root =
      project(tmp, %{
        lib: "defmodule Pkg do\n  def used, do: :ok\n  def spare, do: :ok\nend\n",
        baseline: "dead Pkg.spare/0\n",
        lane: %{
          "packages/app/lib/app.ex" =>
            "defmodule App do\n  def go, do: {Pkg.used(), Pkg.spare()}\nend\n"
        }
      })

    error = assert_raise Mix.Error, fn -> run(root) end
    assert error.message =~ "dead Pkg.spare/0 no longer holds: App calls it"
  end

  @tag scenario: "testing/FR-1249/S3"
  test "a violation the diff adds is the lane's, one the base had is a note", %{tmp_dir: tmp} do
    # An unlisted unused export is a `dead` row the baseline lacks, a
    # reported finding (`platform/FR-040`): the outcome names it, unblocking.
    old = "defmodule Pkg do\n  def used, do: :ok\n  def old, do: :ok\n"

    root =
      project(tmp, %{
        lib: old <> "end\n",
        baseline: "",
        lane: %{"packages/pkg/lib/pkg.ex" => old <> "  def new, do: :ok\nend\n"}
      })

    {outcome, output} = run(root)

    assert {:warned, detail} = outcome
    assert detail =~ "packages/pkg: 1 reported"
    [reported, note] = String.split(output, "base note", parts: 2)
    assert reported =~ "not in surface.baseline: dead Pkg.new/0"
    refute reported =~ "Pkg.old/0"
    assert note =~ "packages/pkg: not in surface.baseline: dead Pkg.old/0"
  end

  test "with no base to compare every finding fails as before", %{tmp_dir: tmp} do
    root =
      project(tmp, %{
        lib: "defmodule Pkg do\n  def used, do: :ok\nend\n",
        baseline: "dead Pkg.gone/0\n",
        lane: %{}
      })

    git(root, ~w(switch -q main))

    error = assert_raise Mix.Error, fn -> run(root) end
    assert error.message =~ "dead Pkg.gone/0 no longer holds"
  end
end
