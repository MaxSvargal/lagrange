defmodule Mix.Tasks.AxonnPlatform.InstallTest do
  @moduledoc "`mix axonn_platform.install` writes a starter product (`platform/FR-065`)."
  use ExUnit.Case, async: true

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

  test "writes the declaration, boot, repo, Note and the summarize pipeline" do
    igniter = Igniter.compose_task(test_project(), "axonn_platform.install", [])

    for path <- @starter, do: assert_creates(igniter, path)

    assert_has_patch(igniter, "mix.exs", """
    + |      mod: {Test.Application, []},
    """)

    assert_creates(igniter, "config/config.exs", file_contents("config/config.exs"))
    assert file_contents("config/config.exs") =~ "config :axonn, product: Test.Product"
    assert_creates(igniter, "lib/test/summarize.ex", file_contents("lib/test/summarize.ex"))
  end

  test "--packages takes the framework's packages by path" do
    test_project()
    |> Igniter.compose_task("axonn_platform.install", ["--packages", "../packages"])
    |> assert_has_patch("mix.exs", """
    + |      {:axonn_engine, path: "../packages/axonn_engine", env: Mix.env()},
    """)
  end

  defp file_contents(path),
    do: Map.fetch!(Axonn.Platform.Starter.files("test"), path)
end
