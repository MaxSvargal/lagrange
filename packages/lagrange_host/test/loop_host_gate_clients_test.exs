# protects: deployment/FR-454/S1, a check host writes its gate clients' keys into the loop owner's authorized keys
# inside one managed block, each `restrict`, and keeps the lines a person wrote outside it
defmodule LagrangeHost.LoopHostGateClientsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-454/S1"

  import LagrangeHost.LoopHostCase

  @bins %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|
  }

  @person "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPerson person@laptop"
  @dev1 "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDev1 dev1@130"
  @mac "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMac max@mac"

  defp converge(dir, clients) do
    write_bins(dir, @bins)

    play(
      dir,
      %{
        "lagrange_loop_owner" => %{"name" => "gate"},
        "lagrange_loop_gate_clients" => clients
      },
      ~w(accounts_exist.yml gate_clients.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}]
    )
  end

  test "a dropped client's key leaves the block and the person's key stays", %{tmp_dir: dir} do
    keys = Path.join(dir, "homes/gate/.ssh/authorized_keys")
    File.mkdir_p!(Path.dirname(keys))
    File.write!(keys, @person <> "\n")

    assert {out, 0} =
             converge(dir, [
               %{"name" => "dev1-130", "key" => @dev1},
               %{"name" => "mac", "key" => @mac}
             ])

    assert File.read!(keys) =~ "restrict " <> @mac, out
    assert {out, 0} = converge(dir, [%{"name" => "dev1-130", "key" => @dev1}])

    text = File.read!(keys)
    assert text =~ @person, out
    assert text =~ ~r/^restrict #{Regex.escape(@dev1)}$/m, out
    refute text =~ @mac, out
    refute text =~ ~r/^#{Regex.escape(@dev1)}$/m, out
    assert File.stat!(keys).mode |> Bitwise.band(0o777) == 0o600
  end

  @tag scenario: "deployment/FR-1525/S1"
  test "with no client and no authorized keys the converge passes and writes none", %{
    tmp_dir: dir
  } do
    keys = Path.join(dir, "homes/gate/.ssh/authorized_keys")
    File.mkdir_p!(Path.dirname(keys))

    assert {out, 0} = converge(dir, [])
    refute File.exists?(keys), out
  end

  test "the last client dropped empties the block and keeps the person's key", %{tmp_dir: dir} do
    keys = Path.join(dir, "homes/gate/.ssh/authorized_keys")
    File.mkdir_p!(Path.dirname(keys))
    File.write!(keys, @person <> "\n")

    assert {out, 0} = converge(dir, [%{"name" => "mac", "key" => @mac}])
    assert File.read!(keys) =~ "restrict " <> @mac, out
    assert {out, 0} = converge(dir, [])

    text = File.read!(keys)
    assert text =~ @person, out
    refute text =~ @mac, out
  end
end
