defmodule Mix.Tasks.Lagrange.ServicesUpTest do
  @moduledoc "`deployment/FR-282`: the framework starts a product's development services."
  use ExUnit.Case, async: true

  @moduletag :docker

  @root Path.expand("../../../../..", __DIR__)

  @tag scenario: "deployment/FR-282/S1"
  test "PostgreSQL comes from the pinned image on 127.0.0.1:5434", _context do
    {cmd, args} = Mix.Tasks.Lagrange.Services.Up.command(@root, ["config", "--format", "json"])
    {out, 0} = System.cmd(cmd, args, env: [{"LAGRANGE_DB_PORT", nil}])
    postgres = JSON.decode!(out)["services"]["postgres"]

    [_, pin] =
      Regex.run(
        ~r/^LAGRANGE_POSTGRES_IMAGE=(\S+)$/m,
        File.read!(Path.join(@root, "services.env"))
      )

    assert postgres["image"] == pin

    assert [%{"host_ip" => "127.0.0.1", "published" => "5434", "target" => 5432}] =
             postgres["ports"]

    # A probe each second only while it starts: later ones pile up on a busy host.
    assert %{"interval" => "1m0s", "start_interval" => "1s", "start_period" => "1m0s"} =
             postgres["healthcheck"]
  end
end
