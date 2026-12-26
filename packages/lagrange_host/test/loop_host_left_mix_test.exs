# protects: a check host that lost its last check host row keeps the `mix` on its PATH at the converge's commit; host 130
# ran a shim of 2026-12-06 until 2026-12-26 and every seat waited in its slots a second time (deployment/FR-9365)
defmodule LagrangeHost.LoopHostLeftMixTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @shim Path.join(LagrangeHost.package_roles(), "loop_host/files/lagrange-mix")

  defp converge(dir, mix, hosts) do
    vars = %{
      "lagrange_loop_mix" => mix,
      "lagrange_loop_check_hosts" => hosts,
      "lagrange_steward_file_owner" => user()
    }

    role = %{"name" => "loop_host", "tasks_from" => "left_mix.yml"}

    {out, status} =
      run_play(dir, vars, [%{"ansible.builtin.import_role" => role}], [], ~w(--tags health))

    assert status == 0, out
  end

  @tag scenario: "deployment/FR-9365/S7"
  test "an old mix is renewed with no check host, none is made, and a check host's own stays", %{
    tmp_dir: dir
  } do
    mix = Path.join(dir, "lagrange-mix")

    converge(dir, mix, [])
    refute File.exists?(mix)

    File.write!(mix, "old")
    converge(dir, mix, [%{"host" => "gate@192.0.2.1", "repos" => ["demo"]}])
    assert File.read!(mix) == "old"

    converge(dir, mix, [])
    assert File.read!(mix) == File.read!(@shim)
  end
end
