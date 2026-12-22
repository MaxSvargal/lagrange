defmodule Lagrange.ModelAccess.FastOutputTest do
  @moduledoc """
  A launch asks for fast output only when its cap grants it and the model
  offers it on the Anthropic API (`model-access/FR-077`).
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Lagrange.ModelAccess.TestSupport.ApiProviderStub

  alias Lagrange.ModelAccess.Api
  alias Lagrange.ModelAccess.Catalog
  alias Lagrange.ModelAccess.Cli.Args
  alias Lagrange.ModelAccess.Seed

  @fast ["--settings", ~s({"fastMode":true})]
  @usage %{input_tokens: 1_000_000, output_tokens: 1_000_000}

  @tag scenario: "model-access/FR-077/S1"
  test "only the enterprise cap grants fast output" do
    assert Seed.caps(:enterprise).fast_output == true

    for plan <- [:free, :pro, :business] do
      refute Map.get(Seed.caps(plan), :fast_output, false), "#{plan}"
    end
  end

  @tag scenario: "model-access/FR-077/S2"
  test "a granted CLI launch of Opus 5.5 sets fast mode, any other launch does not" do
    assert Args.fast_args(fast: true, model: "claude-opus-5-5") == @fast
    assert Args.fast_args(fast: true, model: "claude-opus-5-5", provider: :anthropic) == @fast

    assert Args.fast_args(fast: true, model: "claude-opus-5-6") == []
    assert Args.fast_args(fast: true, model: "claude-sonnet-5-5") == []
    assert Args.fast_args(fast: true, model: "claude-opus-5-5", provider: :bedrock) == []
    assert Args.fast_args(model: "claude-opus-5-5") == []

    args = Args.invocation_args("go", fast: true, model: "claude-opus-5-5")
    assert Enum.chunk_every(args, 2, 1) |> Enum.member?(@fast)
  end

  @tag scenario: "model-access/FR-077/S3"
  test "a granted API call of Opus 5.5 asks for speed fast and is priced at fast rates", %{
    tmp_dir: dir
  } do
    with_config(:lagrange_model_access, [
      {Api, api_key: nil, req_options: [plug: {Req.Test, Api}]}
    ])

    paths = %{storage_path: dir, cwd: dir}

    agent = script([{:text, "done"}, {:text, "done"}])

    assert {:ok, _} =
             Api.invoke("go", paths, api_key: "test", model: "claude-opus-5-5", fast: true)

    assert {:ok, _} =
             Api.invoke("go", paths, api_key: "test", model: "claude-sonnet-5-5", fast: true)

    assert [opus, sonnet] = requests(agent)
    assert opus["speed"] == "fast"
    refute Map.has_key?(sonnet, "speed")

    assert {:ok, fast} = Catalog.price("claude-opus-5-5", @usage, fast: true)
    assert Decimal.equal?(fast, 48)
    assert {:ok, standard} = Catalog.price("claude-opus-5-5", @usage)
    assert Decimal.equal?(standard, 24)

    assert Catalog.price("claude-sonnet-5-5", @usage, fast: true) ==
             Catalog.price("claude-sonnet-5-5", @usage)
  end
end
