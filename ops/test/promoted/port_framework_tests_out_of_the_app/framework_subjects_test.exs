# Promoted from openspec/changes/port-framework-tests-out-of-the-app/contract/framework_subjects_test.exs.
# Promoted out of the change at archive; the original stops running with it.

defmodule Axonn.Promoted.PortFrameworkTestsOutOfTheApp.FrameworkSubjectsTest do
  @moduledoc """
  `testing/FR-022` -- a product app's test is refused when its subject is a
  module a framework package defines.
  """
  use ExUnit.Case, async: true
  @moduletag :tmp_dir

  setup %{tmp_dir: root} do
    put(root, "packages/engine/mix.exs", "defmodule Engine.MixProject do\nend\n")
    put(root, "packages/engine/lib/thread.ex", "defmodule Lagrange.Engine.Thread do\nend\n")
    put(root, "apps/a/lib/store.ex", "defmodule Lagrange.Engine.Store.Ecto do\nend\n")
    put(root, "apps/a/test.ceiling", "hand_written 9\nunkeyed 0\nslow 0\nsync 0\n")

    %{root: root, app: Path.join(root, "apps/a")}
  end

  defp put(root, path, body) do
    file = Path.join(root, path)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, body)
  end

  defp test_file(root, name, subject) do
    put(root, "apps/a/test/#{name}_test.exs", """
    defmodule A.#{Macro.camelize(name)}Test do
      use ExUnit.Case, async: true

      @tag subject: "#{subject}"
      test "it holds", do: assert(true)
    end
    """)
  end

  @tag subject: "Ops.ProductTests/app-test-keyed-package-s-module"
  test "an app test keyed to a package's module is refused", %{root: root, app: app} do
    test_file(root, "thread", "Lagrange.Engine.Thread/forks-at-a-run")

    assert {:over, findings} = Ops.ProductTests.check(app, root: root)

    assert Enum.any?(findings, fn f ->
             f.file == "test/thread_test.exs" and is_integer(f.line) and
               f.detail =~ "Lagrange.Engine.Thread" and f.detail =~ "packages/engine"
           end)
  end

  @tag subject: "Ops.ProductTests/app-module-package-s-namespace-not"
  test "an app module in a package's namespace is not a framework subject", %{
    root: root,
    app: app
  } do
    test_file(root, "store", "Lagrange.Engine.Store.Ecto/writes-a-row")

    assert Ops.ProductTests.findings(app, :framework_subject, root: root) == []
    assert {:ok, []} = Ops.ProductTests.check(app, root: root)
  end
end
