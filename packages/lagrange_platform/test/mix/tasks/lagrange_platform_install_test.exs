defmodule Mix.Tasks.LagrangePlatform.InstallTest do
  @moduledoc "`mix lagrange_platform.install` writes a starter product (`platform/FR-065`)."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test

  @starter ~w(
    lib/test/product.ex
    lib/test/application.ex
    lib/test/repo.ex
    lib/test/notes.ex
    lib/test/notes/note.ex
    lib/test/summarize.ex
    lib/test/summarize/summarizer.ex
    lib/test/pipelines.ex
    priv/repo/migrations/20261025120000_create_notes.exs
    test/test/summarize_test.exs
  )

  @tag subject: "platform/FR-065/writes-the-declaration-boot-repo-note-and-the-summarize"
  test "writes the declaration, boot, repo, Note and the summarize pipeline" do
    igniter = Igniter.compose_task(test_project(), "lagrange_platform.install", [])

    for path <- @starter, do: assert_creates(igniter, path)

    assert_has_patch(igniter, "mix.exs", """
    + |      mod: {Test.Application, []},
    """)

    assert_creates(igniter, "config/config.exs", file_contents("config/config.exs"))
    assert file_contents("config/config.exs") =~ "config :lagrange_platform, product: Test.Product"
    assert_creates(igniter, "lib/test/summarize.ex", file_contents("lib/test/summarize.ex"))
    assert file_contents("config/test.exs") =~ ~s(username: "test_app")
    refute file_contents("config/test.exs") =~ "axonn_app"
  end

  @tag subject: "platform/FR-065/packages-takes-the-frameworks-packages-by-path"
  test "--packages takes the framework's packages by path" do
    test_project()
    |> Igniter.compose_task("lagrange_platform.install", ["--packages", "../packages"])
    |> assert_has_patch("mix.exs", """
    + |      {:lagrange_engine, path: "../packages/lagrange_engine", env: Mix.env()},
    """)
  end

  @tag subject: "platform/FR-065/the-getting-started-guide-lists-the-installers-files"
  test "the getting-started guide lists exactly the files the installer writes" do
    guide = File.read!(Path.expand("../../../documentation/getting-started.md", __DIR__))
    listed = for [_, path] <- Regex.scan(~r/^\| `([^`]+)` \|/m, guide), do: path

    assert Enum.sort(listed) == Enum.sort(Map.keys(Lagrange.Platform.Starter.files("my_product")))
  end

  defp file_contents(path),
    do: Map.fetch!(Lagrange.Platform.Starter.files("test"), path)
end
