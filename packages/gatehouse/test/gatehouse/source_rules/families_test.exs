defmodule Gatehouse.SourceRules.FamiliesTest do
  # protects: a new module of a declared family needs a reasoned exit and its ceiling only falls
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules
  alias Gatehouse.SourceRules.Families

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @config """
  [
    base: "main",
    source_rules: [
      families: [
        [name: :small_validation, match: {:use, "Ash.Resource.Validation"}, max_lines: 5,
         hint: "a rule of the rules section", ceiling: "small.ceiling"],
        [name: :live, match: {:use, "AppWeb", :live_view}, hint: "a recipe",
         when: {Gatehouse.SourceRules.FamiliesTest, :recipe?}],
        [name: :kind, match: {:behaviour, "App.Kind"}, hint: "a point"],
        [name: :total, match: {:path, "lib/app/*_total.ex"}, hint: "the journal"],
        [name: :policies, match: {:block, :policies}, except_block: :custom, hint: "the access section"]
      ]
    ]
  ]
  """

  def recipe?(name, "lib/" <> _), do: name != "AppWeb.Bespoke"

  setup %{tmp_dir: dir} do
    put(dir, ".gatehouse.exs", @config)
    put(dir, "small.ceiling", "1\n")
    put(dir, "lib/app/old.ex", validation("App.Old"))
    git(dir, ["init", "-q", "-b", "main"])
    commit(dir)
    git(dir, ["checkout", "-q", "-b", "work"])
    :ok
  end

  @tag scenario: "testing/FR-12197/S1"
  test "a new family module with no exit is named with its family and hint", %{tmp_dir: dir} do
    put(dir, "small.ceiling", "1\n")
    put(dir, "lib/app/new.ex", validation("App.New"))

    assert [%{file: "lib/app/new.ex", line: 1, message: new}, %{file: "small.ceiling"} = over] =
             findings(dir)

    assert new =~ "App.New is a new small_validation module: a rule of the rules section"
    assert over.message =~ "small_validation has 2 modules with no exit, over 1"
  end

  @tag scenario: "testing/FR-12197/S2"
  test "a reason in either attribute is the exit, a blank one is a finding", %{tmp_dir: dir} do
    exit = ~s([family: :small_validation, reason: "history decides"])
    put(dir, "lib/app/a.ex", validation("App.A", "@moduledoc manual_exit: #{exit}"))
    put(dir, "lib/app/b.ex", validation("App.B", "@manual_exit #{exit}"))
    assert findings(dir) == []

    put(
      dir,
      "lib/app/b.ex",
      validation("App.B", ~s(@manual_exit family: :small_validation, reason: " "))
    )

    assert [%{file: "lib/app/b.ex", message: "App.B leaves small_validation with no reason" <> _}] =
             findings(dir)
  end

  @tag scenario: "testing/FR-12197/S1"
  test "a module the base holds, moved or edited, and one over max_lines pass", %{tmp_dir: dir} do
    File.rm!(Path.join(dir, "lib/app/old.ex"))
    put(dir, "lib/app/moved/old.ex", validation("App.Old", "@x 1"))
    put(dir, "lib/app/long.ex", validation("App.Long", "\n\n\n\n"))
    assert findings(dir) == []
  end

  test "each match form finds its module", %{tmp_dir: dir} do
    put(dir, "lib/live.ex", "defmodule AppWeb.L do\n  use AppWeb, :live_view\nend\n")
    put(dir, "lib/bespoke.ex", "defmodule AppWeb.Bespoke do\n  use AppWeb, :live_view\nend\n")
    put(dir, "lib/component.ex", "defmodule AppWeb.C do\n  use AppWeb, :component\nend\n")
    put(dir, "lib/kind.ex", "defmodule App.K do\n  @behaviour App.Kind\nend\n")

    put(
      dir,
      "lib/app/day_total.ex",
      "defmodule App.DayTotal do\n  defmodule Row do\n  end\nend\n"
    )

    put(dir, "lib/open.ex", "defmodule App.Open do\n  policies do\n    x()\n  end\nend\n")

    put(
      dir,
      "lib/custom.ex",
      "defmodule App.Custom do\n  access do\n    custom do\n      policies do\n        x()\n      end\n    end\n  end\nend\n"
    )

    assert dir |> findings() |> Enum.map(&hd(String.split(&1.message))) |> Enum.sort() ==
             ["App.DayTotal", "App.K", "App.Open", "AppWeb.L"]
  end

  @tag scenario: "testing/FR-12197/S3"
  test "an agent lowers a ceiling and does not raise it", %{tmp_dir: dir} do
    put(dir, "small.ceiling", "2\n")
    commit(dir)
    assert [%{file: "small.ceiling", message: "rose from 1 to 2" <> _}] = findings(dir)

    File.rm!(Path.join(dir, "lib/app/old.ex"))
    put(dir, "small.ceiling", "0\n")
    assert findings(dir) == []
  end

  defp findings(dir), do: SourceRules.findings([Families], dir, config_root: dir)

  defp validation(name, line \\ "@y 1"),
    do: "defmodule #{name} do\n  use Ash.Resource.Validation\n  #{line}\nend\n"

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit(dir) do
    git(dir, ["add", "-A"])
    git(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "c"])
  end

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
end
