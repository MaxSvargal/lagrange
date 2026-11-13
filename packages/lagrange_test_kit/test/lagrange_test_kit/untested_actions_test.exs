defmodule LagrangeTestKit.UntestedActionsTest do
  @moduledoc """
  `testing/FR-077`, `verification/FR-1075`: the untested-actions task reads
  the write code interfaces of the domains the project's apps name and the
  calls under each app's `test/`, and fails only over a `--ceiling`.
  """
  # protects: testing/FR-077, verification/FR-1075
  # Sync: node_cwd -- each case runs the task inside a fixture umbrella, which changes the working directory.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias KitTest.Jottings, as: Notes
  alias Mix.Tasks.LagrangeTestKit.UntestedActions

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @caller """
  defmodule Shop.NotesTest do
    use ExUnit.Case
    alias KitTest.Jottings

    test "a draft is written" do
      assert Jottings.write_draft!("draft").body == "draft"
    end
  end
  """

  setup %{tmp_dir: dir} do
    umbrella(dir, %{"apps/shop/test/shop/notes_test.exs" => @caller})
    with_config(:shop, ash_domains: [Notes])
  end

  @tag scenario: ["verification/FR-1075/S1", "testing/FR-077/S1"]
  @tag subject: "verification/FR-1075/S1/a-project-with-no-axonn-paths"
  test "with no ceiling the count of one is printed, naming the domain, function and action",
       %{tmp_dir: dir} do
    output = capture_io(fn -> in_umbrella(dir, fn -> UntestedActions.run([]) end) end)

    assert output =~ "untested_actions: 1 write actions untested"
    assert output =~ "#{inspect(Notes)}.write_note (create :create)"
    refute output =~ "write_draft"
  end

  @tag scenario: "verification/FR-1075/S2"
  @tag subject: "verification/FR-1075/S2/a-ceiling-flag-holds-the-count"
  test "a ceiling file holding 0 fails naming the count and the file", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "untested_actions.ceiling"), "0\n")

    error =
      assert_raise Mix.Error, fn ->
        in_umbrella(dir, fn -> UntestedActions.run(["--ceiling", "untested_actions.ceiling"]) end)
      end

    assert error.message =~
             "1 write actions no test calls exceed the ceiling 0 in untested_actions.ceiling"

    assert error.message =~ "#{inspect(Notes)}.write_note (create :create)"
  end

  @tag scenario: "testing/FR-077/S2"
  @tag subject: "testing/FR-077/S2/a-read-interface-is-not-counted"
  test "an uncalled read interface is not counted", %{tmp_dir: dir} do
    output = capture_io(fn -> in_umbrella(dir, fn -> UntestedActions.run([]) end) end)

    assert output =~ "untested_actions: 1 write actions untested"
    refute output =~ "list_notes"
  end

  defp umbrella(dir, files) do
    name = "UntestedFixture#{System.unique_integer([:positive])}"

    files
    |> Map.put("mix.exs", """
    defmodule #{name}.MixProject do
      use Mix.Project
      def project, do: [apps_path: "apps", deps: []]
    end
    """)
    |> Map.put("apps/shop/mix.exs", """
    defmodule #{name}.Shop.MixProject do
      use Mix.Project
      def project, do: [app: :shop, version: "0.1.0"]
    end
    """)
    |> Enum.each(fn {path, body} ->
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), body)
    end)
  end

  defp in_umbrella(dir, fun),
    do: Mix.Project.in_project(:untested_fixture, dir, fn _ -> fun.() end)
end
