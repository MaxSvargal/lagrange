defmodule Ops.Gates.ServicePinsTest do
  @moduledoc "`deployment/FR-053`: a package file that writes the Garage pin is refused."
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @sha String.duplicate("ab", 32)
  @aarch64 String.duplicate("cd", 32)
  @vars "packages/lagrange_host/priv/ansible/molecule/cohost/vars/host.yml"

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(dir) do
    SourceRules.load()

    dir
    |> SourceRules.findings("garage_pin_in_services_env")
    |> Enum.map(&{&1.file, &1.line})
    |> Enum.sort()
  end

  @tag subject: "Ops.Gates.SourceRules.ServicePins/refuses-a-written-garage-pin"
  test "a file writing the Garage version or the pinned checksum fails at its line", %{
    tmp_dir: dir
  } do
    put(
      dir,
      "services.env",
      "LAGRANGE_GARAGE_VERSION=v2.4.1\nLAGRANGE_GARAGE_SHA256=#{@sha}\n" <>
        "LAGRANGE_GARAGE_SHA256_AARCH64=#{@aarch64}\n"
    )

    put(dir, @vars, "lagrange_objects_region: garage\nlagrange_garage_version: v2.4.1\n")

    put(dir, "packages/p/priv/vars.yml", "lagrange_garage_digests:\n  x86_64: #{@sha}\n")
    put(dir, "packages/p/priv/arm.yml", "lagrange_garage_digests:\n  aarch64: #{@aarch64}\n")
    put(dir, "packages/p/lib/p.ex", ~s|@pin %{"garage_sha256" => "#{@sha}"}\n|)

    assert findings(dir) == [
             {@vars, 2},
             {"packages/p/lib/p.ex", 1},
             {"packages/p/priv/arm.yml", 2},
             {"packages/p/priv/vars.yml", 2}
           ]
  end

  @tag subject: "Ops.Gates.SourceRules.ServicePins/refuses-a-written-garage-pin"
  test "a file reading the pin from services.env passes", %{tmp_dir: dir} do
    put(dir, "services.env", "LAGRANGE_GARAGE_SHA256=#{@sha}\n")

    put(
      dir,
      @vars,
      "lagrange_garage_version: \"{{ lookup('ansible.builtin.ini', 'LAGRANGE_GARAGE_VERSION', " <>
        "type='properties', file=lagrange_cohost_services) }}\"\n"
    )

    assert findings(dir) == []
  end
end
