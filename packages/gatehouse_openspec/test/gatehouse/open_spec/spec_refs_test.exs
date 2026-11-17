defmodule Gatehouse.OpenSpec.SpecRefsTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.SpecRefs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @spec_path "openspec/specs/billing/spec.md"
  @baseline "refs.baseline"

  setup %{tmp_dir: root} do
    git_init(root)
    config(root, trees: ["apps"], source_dirs: ["lib"], refs: @baseline)

    put(
      root,
      "apps/axonn/lib/axonn/invoice.ex",
      "defmodule Axonn.Invoice do\n  defmodule Line do\n  end\nend\n"
    )

    put(root, "apps/axonn/lib/axonn.ex", "defmodule Axonn do\nend\n")
    put(root, "apps/axonn/test/test_helper.exs", "")
    put(root, @baseline, "")
    :ok
  end

  defp spec(root, body) do
    put(root, @spec_path, "# billing\n\n" <> body)
    commit(root, "spec")
  end

  test "names that exist pass", %{tmp_dir: root} do
    spec(root, """
    `Axonn.Invoice` in `apps/axonn/lib/axonn/invoice.ex`, `apps/axonn/lib/**/*.ex`,
    `Axonn.Invoice.issue/2`, `%Axonn.Invoice{}`, `Gatehouse.Finding`, `text/html`,
    `Gatehouse.OpenSpec` as a namespace and `Invoice.Line` as an alias.

    ```
    `Axonn.Fenced.Away`
    ```
    """)

    assert SpecRefs.findings(root) == []
  end

  @tag scenario: "verification/FR-073/S1"
  test "a removed module fails its spec, though its prefix exists", %{tmp_dir: root} do
    spec(root, "Line one.\nCalls `Axonn.Nowhere.Thing` to bill.\n")

    assert messages(SpecRefs.findings(root)) == [
             "#{@spec_path}:4: spec refs: `Axonn.Nowhere.Thing` names nothing in the tree"
           ]
  end

  @tag scenario: "verification/FR-073/S2"
  test "a moved file fails its spec", %{tmp_dir: root} do
    spec(root, "See `apps/axonn/lib/axonn/gone.ex` and `apps/axonn/lib/nowhere/*.ex`.\n")

    assert messages(SpecRefs.findings(root)) == [
             "#{@spec_path}:3: spec refs: `apps/axonn/lib/axonn/gone.ex` names nothing in the tree",
             "#{@spec_path}:3: spec refs: `apps/axonn/lib/nowhere/*.ex` names nothing in the tree"
           ]
  end

  @tag scenario: "verification/FR-073/S3"
  test "a baseline row that resolves, or that no spec names, is stale", %{tmp_dir: root} do
    spec(root, "Calls `Axonn.Example.Widget` and `Axonn.Invoice`.\n")

    put(
      root,
      @baseline,
      "# illustrative\nAxonn.Example.Widget\nAxonn.Invoice\nAxonn.Unused.Name\n"
    )

    assert messages(SpecRefs.findings(root)) == [
             "#{@baseline}: spec refs: `Axonn.Invoice` now resolves; remove the row",
             "#{@baseline}: spec refs: `Axonn.Unused.Name` is named by no spec; remove the row"
           ]
  end

  test "a beam left in _build by an app the project no longer has resolves nothing",
       %{tmp_dir: root} do
    ebin = Path.join(root, "_build/test/lib/gone_engine/ebin")
    stale_beam(ebin, Axonn.Engine.StaleGates)
    on_exit(fn -> Code.delete_path(ebin) end)

    spec(root, "Runs `Axonn.Engine.StaleGates`.\n")
    put(root, @baseline, "Axonn.Engine.StaleGates\n")

    assert Code.ensure_loaded?(Axonn.Engine.StaleGates)
    assert SpecRefs.findings(root) == []
  end

  defp stale_beam(ebin, module) do
    [{^module, binary}] = Code.compile_string("defmodule #{inspect(module)} do\nend\n")
    :code.purge(module)
    :code.delete(module)
    File.mkdir_p!(ebin)
    File.write!(Path.join(ebin, "#{module}.beam"), binary)
    Code.prepend_path(ebin)
  end

  @tag scenario: "gates/FR-029/S1"
  test "a glob matching a tracked file resolves", %{tmp_dir: root} do
    put(root, "packages/demo/lib/demo/thing.ex", "")
    spec(root, "See `packages/*/lib/**/*.ex` and `packages/demo/{lib,test}/`.\n")

    assert SpecRefs.findings(root) == []
  end

  @tag scenario: "gates/FR-029/S2"
  test "a glob matching only an untracked file names nothing", %{tmp_dir: root} do
    put(root, "packages/demo/lib/demo.ex", "")
    spec(root, "Logs in `packages/*/tmp/*.log`.\n")
    put(root, "packages/demo/tmp/run.log", "")

    assert messages(SpecRefs.findings(root)) == [
             "#{@spec_path}:3: spec refs: `packages/*/tmp/*.log` names nothing in the tree"
           ]
  end

  @tag scenario: "gates/FR-029/S3"
  test "a wildcard does not match a dot file", %{tmp_dir: root} do
    put(root, "packages/demo/.formatter.exs", "")
    spec(root, "Formats with `packages/demo/*.exs`.\n")

    assert messages(SpecRefs.findings(root)) == [
             "#{@spec_path}:3: spec refs: `packages/demo/*.exs` names nothing in the tree"
           ]
  end

  # guards: gates/FR-029 - a nested untracked checkout with _build and deps
  # under the root is neither read nor matched.
  test "an untracked nested checkout with _build and deps resolves no glob", %{tmp_dir: root} do
    put(root, "apps/axonn/lib/axonn/extra.ex", "")
    spec(root, "Builds `apps/*/_build/**/*.beam` and `apps/*/deps/*/mix.exs`.\n")

    nested = Path.join(root, "apps/park-probe")
    put(nested, "_build/test/lib/x/ebin/X.beam", "")
    put(nested, "deps/x/mix.exs", "")
    File.chmod!(Path.join(nested, "deps"), 0o000)
    on_exit(fn -> File.chmod(Path.join(nested, "deps"), 0o755) end)

    assert messages(SpecRefs.findings(root)) == [
             "#{@spec_path}:3: spec refs: `apps/*/_build/**/*.beam` names nothing in the tree",
             "#{@spec_path}:3: spec refs: `apps/*/deps/*/mix.exs` names nothing in the tree"
           ]
  end

  test "with no refs setting the check finds nothing", %{tmp_dir: root} do
    config(root, [])
    spec(root, "`Axonn.Nowhere.Thing`\n")
    assert SpecRefs.findings(root) == []
  end
end
