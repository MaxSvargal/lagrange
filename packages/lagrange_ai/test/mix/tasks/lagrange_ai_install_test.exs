defmodule Mix.Tasks.LagrangeAi.InstallTest do
  @moduledoc "The installers write what was recorded (`platform/FR-098`)."
  use ExUnit.Case, async: true

  import Igniter.Test

  alias Gatehouse.Tests.Golden

  @moduletag closure: :tree

  defp golden(name, files),
    do: Golden.check(name, files, Path.expand("../../golden", __DIR__))

  defp written(igniter) do
    for source <- Rewrite.sources(igniter.rewrite), into: %{} do
      {Rewrite.Source.get(source, :path), Rewrite.Source.get(source, :content)}
    end
  end

  defp installed(task, files \\ %{}) do
    test_project(app_name: :shop_floor, files: files)
    |> Igniter.compose_task(task, [])
    |> written()
  end

  @tag scenario: "platform/FR-098/S3"

  @tag subject: "platform/FR-098/S3/the-chat-for-a-project-with-and-without"
  test "the chat, for a project with and without accounts" do
    golden("chat", installed("lagrange_ai.install.chat"))

    golden(
      "chat_who",
      installed("lagrange_ai.install.chat", %{
        "lib/shop_floor_web/who.ex" => "defmodule ShopFloorWeb.Who do\nend\n"
      })
    )
  end

  @tag scenario: "platform/FR-098/S3"

  @tag subject: "platform/FR-098/S3/the-assistant"
  test "the assistant" do
    golden("assistant", installed("lagrange_ai.install.assistant"))
  end
end
