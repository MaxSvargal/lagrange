Ops.TestSupport.MeasuredTree.warm(:domain_graph, Path.expand("../../../..", __DIR__))

defmodule Axonn.Promoted.MakeThePlatformNameNothingAbove.PlatformNamesNothingAboveTest do
  @moduledoc """
  `platform/FR-001/S1` -- no platform service references a layer above it.
  `platform/FR-001/S2` -- every directory is a measured node with one layer.
  `platform/FR-001/S3` -- a module assembled from its name is still a reference.
  """
  use ExUnit.Case, async: true

  @platform ~w(Accounts Assets Billing Mailer Metering Operators Passkeys
               Storage Tenancy Axonn)
  @above ~w(Engine ModelAccess Tracing Build Design Studio Release Application
            Routing Hosting)

  defp repo_root, do: Path.expand("../../../..", __DIR__)

  @tag subject: "platform/FR-001/no-platform-node-references-a-framework"
  test "no platform node references a framework, product or shell node" do
    measured = Ops.TestSupport.MeasuredTree.domain_graph(repo_root())

    edges =
      for from <- @platform,
          to <- @above,
          count = Map.get(measured, {from, to}, 0),
          count > 0,
          do: {from, to, count}

    assert edges == [], "platform services reference layers above them: #{inspect(edges)}"
  end

  @tag subject: "platform/FR-001/every-directory-under-lib-axonn-is"
  test "every directory under lib/axonn is a node with exactly one layer" do
    root = Path.join(repo_root(), Ops.DomainGraph.source_root())

    directories =
      for entry <- File.ls!(root), File.dir?(Path.join(root, entry)), do: Macro.camelize(entry)

    layers = Ops.DomainGraph.layers()

    assert directories -- Ops.DomainGraph.nodes() == []
    assert Ops.DomainGraph.nodes() -- Map.keys(layers) == []
    assert (layers |> Map.values() |> Enum.uniq()) -- [:l1, :l2, :l3] == []

    for node <- @platform, do: assert(layers[node] == :l1, "#{node} is not in L1")
    for node <- @above, do: assert(layers[node] in [:l2, :l3], "#{node} is not above L1")
  end

  @tag subject: "platform/FR-001/module-concat-over-a-name-and"
  @tag :tmp_dir
  test "Module.concat over a name and an Elixir. atom count as references", %{tmp_dir: tmp_dir} do
    source = """
    defmodule Probe do
      @a Module.concat(~w(Lagrange Engine Role))
      @b Module.concat([Axonn, Design, Reference])
      @c :"Elixir.Axonn.Studio.Telemetry"
      def all, do: [@a, @b, @c]
    end
    """

    path = Path.join(tmp_dir, "probe.ex")
    File.write!(path, source)

    assert Enum.sort(Ops.DomainGraph.references(path)) == [:Design, :Engine, :Studio]
  end
end
