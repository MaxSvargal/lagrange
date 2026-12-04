# protects: deployment/FR-1521/S3, the loop operator's authorized keys hold the inventory's keys in one managed
# block, replaced in place on each converge, and a key a person added outside it survives every converge
defmodule LagrangeHost.LoopHostOperatorKeysTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-1521/S3"

  import LagrangeHost.LoopHostCase

  @person "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPerson person@laptop"
  @orch "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOrch orchestrator@130"
  @next "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINext orchestrator@131"

  defp converge(dir, keys) do
    write_bins(dir, %{})

    play(
      dir,
      %{
        "lagrange_loop_operator" => "loopops",
        "lagrange_loop_operator_home" => Path.join(dir, "homes/loopops"),
        "lagrange_loop_operator_create_account" => false,
        "lagrange_loop_operator_keys" => keys
      },
      ~w(operator_keys.yml),
      []
    )
  end

  defp keys(dir), do: Path.join(dir, "homes/loopops/.ssh/authorized_keys")
  defp lines(dir), do: dir |> keys() |> File.read!() |> String.split("\n", trim: true)

  test "a key a person added survives a converge, and the managed keys are replaced in place", %{
    tmp_dir: dir
  } do
    assert {_, 0} = converge(dir, [@orch])
    File.write!(keys(dir), File.read!(keys(dir)) <> @person <> "\n")

    assert {out, 0} = converge(dir, [@next])

    assert lines(dir) == [
             "# BEGIN lagrange_loop_operator_keys",
             @next,
             "# END lagrange_loop_operator_keys",
             @person
           ],
           out

    assert File.stat!(keys(dir)).mode |> Bitwise.band(0o777) == 0o600
    assert {out, 0} = converge(dir, [@next])
    assert out =~ ~r/changed=0\b/, out
  end

  test "the keys an earlier converge wrote whole move into the block once, the person's stay", %{
    tmp_dir: dir
  } do
    File.mkdir_p!(Path.dirname(keys(dir)))
    File.write!(keys(dir), Enum.join([@orch, @person], "\n") <> "\n")

    assert {out, 0} = converge(dir, [@orch])

    assert lines(dir) == [
             @person,
             "# BEGIN lagrange_loop_operator_keys",
             @orch,
             "# END lagrange_loop_operator_keys"
           ],
           out
  end
end
