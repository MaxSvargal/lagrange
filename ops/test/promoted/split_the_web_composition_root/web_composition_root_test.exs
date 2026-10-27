Ops.TestSupport.MeasuredTree.warm(:layer_violations, Path.expand("../../../..", __DIR__))

defmodule Axonn.Promoted.SplitTheWebCompositionRoot.WebCompositionRootTest do
  @moduledoc """
  Promoted out of the archived change split-the-web-composition-root.

  `platform/FR-049/S1` -- no framework web file names a product module.
  `platform/FR-049/S2` -- the composition is product and the base is framework.
  """
  use ExUnit.Case, async: true

  @layers Ops.Layers
  @web ["apps/axonn_web/lib/", "packages/lagrange_web_kit/lib/"]

  defp repo_root, do: Path.expand("../../../..", __DIR__)

  @tag scenario: "platform/FR-049/S1"
  test "the layer check reports nothing from the web app" do
    from_web =
      for {kind, file, module} <- Ops.TestSupport.MeasuredTree.layer_violations(repo_root()),
          String.starts_with?(file, @web),
          do: "#{kind} #{file} #{inspect(module)}"

    assert from_web == [], Enum.join(from_web, "\n")
  end

  @product ~w(
    apps/axonn_web/lib/axonn_web/application.ex
    apps/axonn_web/lib/axonn_web/endpoint.ex
    apps/axonn_web/lib/axonn_web/router.ex
    apps/axonn_web/lib/axonn_web/plugs/front_door.ex
    apps/axonn_web/lib/axonn_web/plugs/cold_start.ex
  )

  @framework ~w(
    packages/lagrange_web_kit/lib/lagrange_web.ex
    packages/lagrange_web_kit/lib/lagrange_web/identity_announcement.ex
    packages/lagrange_web_kit/lib/lagrange_web/live/sandbox_hook.ex
    packages/lagrange_web_kit/lib/lagrange_web/plugs/load_scope.ex
  )

  @tag scenario: "platform/FR-049/S2"
  test "the composition files are product and the base files framework" do
    declaration = @layers.declaration(repo_root())

    assert Map.new(@product, &{&1, @layers.layer(&1, declaration)}) ==
             Map.new(@product, &{&1, :product})

    assert Map.new(@framework, &{&1, @layers.layer(&1, declaration)}) ==
             Map.new(@framework, &{&1, :framework})
  end

  @tag scenario: "platform/FR-049/S2"

  @tag subject: "platform/FR-049/S2/base-s-verified-routes-use-configured"
  test "the base's verified routes use the configured endpoint and router" do
    config = Config.Reader.read!(Path.join(repo_root(), "config/config.exs"), env: :test)
    base = config |> Keyword.fetch!(:axonn_web) |> Keyword.get(LagrangeWeb, [])

    assert base[:endpoint] == AxonnWeb.Endpoint
    assert base[:router] == AxonnWeb.Router
  end
end
