defmodule Lagrange.ModelAccess.Api.PromptCacheTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Lagrange.ModelAccess.TestSupport.ApiProviderStub

  alias Lagrange.ModelAccess.Api

  @ephemeral %{"type" => "ephemeral"}

  setup %{tmp_dir: dir} do
    with_config(:lagrange_model_access, [
      {Api, api_key: nil, req_options: [plug: {Req.Test, Api}]}
    ])

    {:ok, paths: %{storage_path: dir, cwd: dir}}
  end

  defp marked(messages) do
    for message <- messages,
        %{"cache_control" => _} = block <- List.wrap(message["content"]),
        do: block
  end

  @tag scenario: "model-access/FR-060/S1"
  test "the second request of a loop marks the history it has sent", ctx do
    agent = script([{:tool, "NoSuchTool", %{}}, {:text, "done"}])

    assert {:ok, _} = Api.invoke("go", ctx.paths, api_key: "test", system: ["Be terse."])

    [first, second] = requests(agent)

    assert [%{"cache_control" => @ephemeral, "text" => system}] = second["system"]
    assert system =~ "Be terse."

    assert [%{"cache_control" => @ephemeral, "type" => "text", "text" => "go"}] =
             first["messages"] |> List.last() |> Map.fetch!("content")

    assert [_prompt, _assistant, last] = second["messages"]
    assert [%{"type" => "tool_result", "cache_control" => @ephemeral}] = last["content"]

    assert [_only_the_last] = marked(second["messages"]),
           "a breakpoint from an earlier turn still stands in the history"
  end

  @tag subject: "model-access/FR-060/the-saved-session-carries-no-marks"
  test "the saved session carries no marks", ctx do
    script([{:tool, "NoSuchTool", %{}}, {:text, "done"}])

    assert {:ok, _} = Api.invoke("go", ctx.paths, api_key: "test", session_id: "s")

    saved =
      [ctx.paths.storage_path, ".api-sessions", "s.json"]
      |> Path.join()
      |> File.read!()
      |> JSON.decode!()

    assert length(saved) == 4
    assert marked(saved) == []
  end
end
