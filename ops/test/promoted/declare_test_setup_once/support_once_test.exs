defmodule Axonn.Promoted.DeclareTestSetupOnce.SupportOnceTest do
  @moduledoc """
  Promoted out of the archived change declare-test-setup-once.

  `testing/FR-070` -- one test-support module per name, compiled with its tree.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @core ["apps/axonn/test/support", "apps/axonn/test/promoted/*/support"]
  @builds %{
    "axonn" => [],
    "axonn_web" => ["apps/axonn_web/test/support", "apps/axonn_web/test/promoted/*/support"],
    "axonn_admin" => ["apps/axonn_admin/test/support", "apps/axonn_admin/test/promoted/*/support"]
  }

  defp files(globs) do
    for glob <- globs,
        file <- Path.wildcard(Path.join([@root, glob, "**", "*.{ex,exs}"])),
        do: file
  end

  defp modules(file) do
    for [_, name] <- Regex.scan(~r/^defmodule\s+([A-Z][\w.]*)\s+do/m, File.read!(file)),
        do: {name, Path.relative_to(file, @root)}
  end

  describe "a test build's support trees" do
    @describetag scenario: "testing/FR-070/S1"

    for {app, own} <- @builds do
      test "#{app}: each module name is defined in one file, and promoted support is compiled" do
        defined = Enum.flat_map(files(@core ++ unquote(own)), &modules/1)

        duplicates =
          defined
          |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
          |> Enum.filter(fn {_name, paths} -> length(Enum.uniq(paths)) > 1 end)

        assert duplicates == []

        mix = Path.join([@root, "apps", unquote(app), "mix.exs"])

        assert String.contains?(File.read!(mix), "test/promoted"),
               "#{mix} compiles no promoted support"
      end
    end
  end

  describe "a promoted test reaching its change's support" do
    @describetag scenario: "testing/FR-070/S2"

    test "the helper is compiled with the build, and no test script requires it" do
      app = Path.join(@root, "apps/axonn")
      helper = "test/promoted/support/conversation_world.ex"

      assert File.read!(Path.join(app, helper)) =~ "defmodule Promoted.Support.ConversationWorld"

      assert File.read!(Path.join(app, "mix.exs")) =~
               ~s|Path.wildcard("test/promoted/**/support/*.ex")|

      compiled =
        app
        |> Path.join("test/promoted/**/support/*.ex")
        |> Path.wildcard()
        |> Enum.map(&Path.relative_to(&1, app))

      assert helper in compiled

      for script <- Path.wildcard(Path.join(app, "test/**/*.exs")) do
        refute File.read!(script) =~ ~r/Code\.require_file\([^)]*conversation_world/, script
      end
    end
  end
end
