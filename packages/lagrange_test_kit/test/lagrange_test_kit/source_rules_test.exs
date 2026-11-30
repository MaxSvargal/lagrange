defmodule LagrangeTestKit.SourceRulesTest do
  use ExUnit.Case, async: false

  alias Gatehouse.SourceRules

  alias LagrangeTestKit.SourceRules.{FormRecovery, JourneyWaits, PlatformReads, SmokeFiles}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(module, dir, name),
    do: SourceRules.findings([module], dir, name, config_root: dir)

  @tag scenario: "testing/FR-1136/S1"
  test "under the preset a product test reading a platform path fails the gate naming the rule, file and line",
       %{tmp_dir: dir} do
    put(dir, ".gatehouse.exs", """
    [
      gates: [preset: :product],
      source_rules: [platform_reads: [tests: "apps/*/test/**/*.exs", allowed: %{}]]
    ]
    """)

    put(dir, "apps/shop/test/reads_test.exs", """
    defmodule Shop.ReadsTest do
      @moduledoc "Mentions packages/lagrange_core in prose."
      test "x" do
        File.read!(Path.join(Mix.Project.deps_paths()[:lagrange], "packages/lagrange_core/mix.exs"))
      end
    end
    """)

    put(dir, "apps/shop/test/clean_test.exs", "# packages/lagrange_core\n:ok\n")

    assert PlatformReads in SourceRules.preset_modules(dir)

    error = assert_raise Mix.Error, fn -> SourceRules.run(dir) end
    assert error.message =~ "apps/shop/test/reads_test.exs:4: platform_reads:"
    refute error.message =~ "clean_test.exs"
  end

  test "a permitted reader passes and a permitted file that stopped reading is named",
       %{tmp_dir: dir} do
    put(dir, ".gatehouse.exs", """
    [source_rules: [platform_reads: [
      tests: "apps/*/test/**/*.exs",
      allowed: %{"apps/a/test/one_test.exs" => "why", "apps/a/test/gone_test.exs" => "why"}
    ]]]
    """)

    put(dir, "apps/a/test/one_test.exs", ~s[Mix.Project.deps_paths()\n])
    put(dir, "apps/a/test/gone_test.exs", ":ok\n")

    assert [%{file: "apps/a/test/gone_test.exs", line: nil}] =
             findings(PlatformReads, dir, "platform_reads")
  end

  test "without the preset no shipped rule runs", %{tmp_dir: dir} do
    put(dir, ".gatehouse.exs", "[gates: [precommit: [:format]]]\n")
    assert SourceRules.preset_modules(dir) == []
  end

  test "a live form with a text input is named unless it recovers, keeps a draft or is marked",
       %{tmp_dir: dir} do
    put(
      dir,
      ".gatehouse.exs",
      ~s([source_rules: [form_recovery: [sources: "apps/*/lib/**/*.ex"]]])
    )

    input = ~s(<.input field={@form[:name]} type="text" />)

    for {name, open} <- [
          lost: ~s(<.form for={@form} id="f" phx-submit="save">),
          no_id: ~s(<.form for={@form} phx-change="edit" phx-submit="save">),
          recovers: ~s(<.form for={@form} id="f" phx-change="edit" phx-submit="save">),
          marked: ~s(<.form for={@form} phx-auto-recover="ignore" phx-submit="save">),
          dead: ~s(<.form for={@form} action="/save">)
        ] do
      put(dir, "apps/web/lib/#{name}.ex", "~H\"\"\"\n#{open}\n  #{input}\n</.form>\n\"\"\"\n")
    end

    put(
      dir,
      "apps/web/lib/kept.ex",
      ~s[<form id="k" phx-submit="go">\n  <textarea name="t" {Draft.field("k")}></textarea>\n</form>\n]
    )

    put(
      dir,
      "apps/web/lib/checkbox.ex",
      ~s(<form id="c" phx-submit="go"><input type="checkbox" name="c" /></form>\n)
    )

    assert dir |> then(&findings(FormRecovery, &1, "form_recovery")) |> Enum.map(& &1.file) ==
             ["apps/web/lib/lost.ex", "apps/web/lib/no_id.ex"]
  end

  test "a smoke file that defines a helper or declares no smoke journey is named",
       %{tmp_dir: dir} do
    put(dir, ".gatehouse.exs", ~s([source_rules: [smoke_files: [glob: "test/*_smoke_test.exs"]]]))

    put(dir, "test/good_smoke_test.exs", "journey \"a\", smoke: true do\n  :ok\nend\n")

    put(
      dir,
      "test/bad_smoke_test.exs",
      "journey \"b\", smoke: true do\n  :ok\nend\ndefp helper, do: :ok\n"
    )

    put(dir, "test/none_smoke_test.exs", "journey \"c\", [] do\n  :ok\nend\n")

    assert [bad, none] = findings(SmokeFiles, dir, "smoke_files_hold_journeys")
    assert %{file: "test/bad_smoke_test.exs", message: "defines defp helper"} = bad
    assert %{file: "test/none_smoke_test.exs", message: "declares no smoke journey"} = none
  end

  test "a journey or its required support that polls from the host is named, unless permitted",
       %{tmp_dir: dir} do
    put(dir, ".gatehouse.exs", """
    [source_rules: [journey_waits: [
      journeys: "test/browser/*_test.exs",
      allowed: %{"test/browser/kept_test.exs" => "waits on server state"},
      hint: "use Case.await_page/4"
    ]]]
    """)

    put(
      dir,
      "test/browser/a_test.exs",
      ~s[Code.require_file("../support/wait.ex", __DIR__)\n:ok\n]
    )

    put(
      dir,
      "test/support/wait.ex",
      "# Eventually.holds?(x)\n:ok\nEventually.holds?(fn -> true end)\n"
    )

    put(dir, "test/browser/kept_test.exs", "Eventually.value!(fn -> 1 end)\n")
    put(dir, "test/browser/page_test.exs", "await_page(session, \"#x\", :visible, 1000)\n")

    assert [%{file: "test/support/wait.ex", line: 3, message: message}] =
             findings(JourneyWaits, dir, "journey_waits")

    assert message =~ "use Case.await_page/4"
  end

  @tag scenario: "testing/FR-1626/S1"
  test "under the preset a product's declared rows run, naming the file and line",
       %{tmp_dir: dir} do
    put(dir, ".gatehouse.exs", """
    [gates: [preset: :product], source_rules: [declared: "ops/rules.exs"]]
    """)

    put(dir, "ops/rules.exs", """
    [no_repo_calls: [in: ["lib/**/*.ex"], match: ~r/Repo\\./, only: ["lib/shop/repo_seam.ex"],
      message: "calls the Repo outside its seam"]]
    """)

    put(dir, "lib/shop/orders.ex", "defmodule Shop.Orders do\n  def all, do: Repo.all(O)\nend\n")

    put(
      dir,
      "lib/shop/repo_seam.ex",
      "defmodule Shop.RepoSeam do\n  def a, do: Repo.all(O)\nend\n"
    )

    assert Gatehouse.SourceRules.Declared in SourceRules.preset_modules(dir)

    assert [%{file: "lib/shop/orders.ex", line: 2, message: "calls the Repo outside its seam"}] =
             findings(Gatehouse.SourceRules.Declared, dir, "no_repo_calls")
  end
end
