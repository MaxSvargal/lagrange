for {module, file} <- [
      {Ops.DomainGraph, "domain_graph.ex"},
      {Ops.ContextExports, "context_exports.ex"}
    ],
    !Code.ensure_loaded?(module) do
end

defmodule Axonn.Promoted.ShrinkTheContextExports.ExportsTest do
  @moduledoc """
  Promoted out of the archived change shrink-the-context-exports.

  `platform/FR-030/S1` -- a configured domain's resource is reached without being listed.
  `platform/FR-030/S2` -- a module's definition does not reference it.
  `platform/FR-030/S3` -- an export nothing outside names fails.
  `platform/FR-030/S4` -- the tree has no dead or generated listing: the
  `context_exports` precommit step.
  `platform/FR-031/S1` -- a context above its ceiling fails.
  `platform/FR-031/S2` -- a context below its ceiling fails until it is lowered.
  `platform/FR-031/S3` -- the tree matches its ceilings.
  """
  use ExUnit.Case, async: true

  defp repo_root, do: Path.expand("../../../..", __DIR__)

  defp write!(root, relative, source) do
    path = Path.join(root, relative)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, source)
  end

  @tag :tmp_dir
  @tag subject: "platform/FR-030/resource-of-configured-domain-needs"
  test "a resource of a configured domain needs no listing", %{tmp_dir: root} do
    write!(root, "apps/axonn/lib/axonn/x/x.ex", "defmodule Axonn.X do\nend\n")
    write!(root, "apps/axonn/lib/axonn/x/r.ex", "defmodule Axonn.X.R do\nend\n")

    write!(root, "apps/axonn/lib/axonn/y/caller.ex", """
    defmodule Axonn.Y.Caller do
      def r, do: Axonn.X.R
    end
    """)

    domains = [{Axonn.X, [Axonn.X.R]}]
    bare = %{"X" => [layer: :l1, exports: []], "Y" => [layer: :l3, exports: []]}
    assert Ops.ContextExports.violations(root, bare, domains) == []

    listed = put_in(bare, ["X", :exports], [Axonn.X.R])
    assert Ops.ContextExports.generated_listings(listed, domains) == [Axonn.X.R]
  end

  @tag :tmp_dir
  @tag subject: "platform/FR-030/stub-own-name-is-not"
  test "a stub's own name is not a reference, its delegate is", %{tmp_dir: root} do
    write!(root, "apps/axonn/lib/axonn/z/target.ex", """
    defmodule Axonn.Z.Target do
      def perform(job), do: job
    end
    """)

    write!(root, "apps/axonn/lib/axonn/y/stubs.ex", """
    defmodule Axonn.X.OldWorker do
      defdelegate perform(job), to: Axonn.Z.Target
    end
    """)

    declaration = %{
      "X" => [layer: :l1, exports: []],
      "Y" => [layer: :l3, exports: []],
      "Z" => [layer: :l1, exports: []]
    }

    assert Ops.ContextExports.violations(root, declaration, []) == [
             {"apps/axonn/lib/axonn/y/stubs.ex", Axonn.Z.Target}
           ]
  end

  @tag :tmp_dir
  @tag subject: "platform/FR-030/listed-export-nobody-outside-names"
  test "a listed export nobody outside names is reported", %{tmp_dir: root} do
    write!(root, "apps/axonn/lib/axonn/x/used.ex", "defmodule Axonn.X.Used do\nend\n")
    write!(root, "apps/axonn/lib/axonn/x/dead.ex", "defmodule Axonn.X.Dead do\nend\n")

    write!(root, "apps/axonn/lib/axonn/y/caller.ex", """
    defmodule Axonn.Y.Caller do
      def used, do: Axonn.X.Used
    end
    """)

    declaration = %{
      "X" => [layer: :l1, exports: [Axonn.X.Used, Axonn.X.Dead]],
      "Y" => [layer: :l3, exports: []]
    }

    assert Ops.ContextExports.unused(root, declaration) == [Axonn.X.Dead]
  end

  @tag subject: "platform/FR-030/one-export-over-ceiling-is"
  test "one export over the ceiling is reported with both numbers" do
    declaration = %{"X" => [layer: :l1, exports: [Axonn.X.A, Axonn.X.B]]}

    assert Ops.ContextExports.ceiling_drift(declaration, %{"X" => 1}) == [
             {"X", 2, 1}
           ]
  end

  @tag subject: "platform/FR-030/count-under-ceiling-is-reported"
  test "a count under the ceiling is reported until the ceiling is lowered" do
    declaration = %{"X" => [layer: :l1, exports: [Axonn.X.A]]}
    assert Ops.ContextExports.ceiling_drift(declaration, %{"X" => 3}) == [{"X", 1, 3}]
    assert Ops.ContextExports.ceiling_drift(declaration, %{"X" => 1}) == []
  end

  @tag subject: "platform/FR-030/committed-ceilings-equal-every-context"
  test "the committed ceilings equal every context's count" do
    declaration = Ops.ContextExports.contexts(repo_root())
    ceilings = Ops.ContextExports.ceilings(repo_root())

    assert Ops.ContextExports.ceiling_drift(declaration, ceilings) == []
  end
end
