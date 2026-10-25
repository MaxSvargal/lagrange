# Promoted from openspec/changes/run-machine-global-tests-side-by-side/contract/sync_reason_test.exs.
# Promoted out of the change at archive; the original stops running with it.

defmodule Axonn.Promoted.RunMachineGlobalTestsSideBySide.SyncReasonTest do
  @moduledoc "`testing/FR-028` -- a machine-global module's serial reason names a declared resource."
  use ExUnit.Case, async: true
  @moduletag :tmp_dir

  setup %{tmp_dir: root} do
    app = Path.join(root, "apps/a")

    put(
      app,
      "test.ceiling",
      "hand_written 99\nunkeyed 99\nslow 0\nsync 99\nmachine_global_sync 1\n"
    )

    put(app, "test/shares.exs", "[docker_host: 2, app_env: 1]\n")
    %{app: app}
  end

  defp put(app, path, body) do
    file = Path.join(app, path)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, body)
  end

  defp module(app, name, reason) do
    put(app, "test/#{name}_test.exs", """
    defmodule A.#{Macro.camelize(name)}Test do
      # Sync: #{reason}
      use ExUnit.Case, async: false
      @moduletag :machine_global

      @tag subject: "A.#{name}"
      test "it holds", do: :ok
    end
    """)
  end

  defp findings(app) do
    case Ops.ProductTests.check(app) do
      {:over, findings} -> findings
      {:ok, []} -> []
    end
  end

  @tag subject: "Ops.ProductTests/sync-reason-a-free-text-reason-is-refused-at"
  test "a free-text reason is refused at its line, naming the declared resources", %{app: app} do
    module(app, "free", "writes to the cluster")

    assert [finding] = Enum.filter(findings(app), &(&1.file == "test/free_test.exs"))
    assert finding.line == 3
    assert finding.detail =~ "docker_host"
    assert finding.detail =~ "app_env"
  end

  @tag subject: "Ops.ProductTests/sync-reason-a-reason-that-begins-with-declared-names"
  test "a reason that begins with declared names passes", %{app: app} do
    module(app, "declared", "app_env -- the endpoint is started once per node")

    assert findings(app) == []
  end

  @tag subject: "Ops.ProductTests/sync-reason-one-more-serial-machine-global-module-than"
  test "one more serial machine-global module than the ceiling is refused, naming it",
       %{app: app} do
    module(app, "first", "app_env")
    module(app, "second", "docker_host, app_env -- boots the endpoint")

    named = for f <- findings(app), f.detail =~ "machine_global_sync 2 > 1", do: f.file
    assert "test/second_test.exs" in named
  end
end
