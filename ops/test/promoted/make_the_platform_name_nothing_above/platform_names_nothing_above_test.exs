Ops.TestSupport.MeasuredTree.warm(:domain_graph, Path.expand("../../../..", __DIR__))

defmodule Axonn.Promoted.MakeThePlatformNameNothingAbove.PlatformNamesNothingAboveTest do
  @moduledoc """
  `platform/FR-001/S1` -- no platform service references a layer above it.
  `platform/FR-001/S3` -- a module assembled from its name is still a reference.
  """
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  @platform ~w(Accounts Assets Billing Mailer Metering Operators Passkeys
               Storage Tenancy Lagrange)
  @above ~w(Engine ModelAccess Tracing Deliverables Observability)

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

  @tag subject: "platform/FR-001/module-concat-over-a-name-and"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "Module.concat over a name and an Elixir. atom count as references", %{tmp_dir: tmp_dir} do
    source = """
    defmodule Probe do
      @a Module.concat(~w(Lagrange Engine Role))
      @b Module.concat([Lagrange, Platform, Reference])
      @c :"Elixir.Lagrange.ModelAccess.Telemetry"
      def all, do: [@a, @b, @c]
    end
    """

    path = Path.join(tmp_dir, "probe.ex")
    File.write!(path, source)

    assert Enum.sort(
             path
             |> Gatehouse.Graph.References.walk(Lagrange)
             |> Gatehouse.Graph.References.segments(Lagrange)
           ) == [:Engine, :ModelAccess, :Platform]
  end
end
