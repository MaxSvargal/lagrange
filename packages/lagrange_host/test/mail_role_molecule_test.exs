defmodule LagrangeHost.MailRoleMoleculeTest do
  @moduledoc "`deployment/FR-364`: the `mail` role, on a host that declares it and on one that does not."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag timeout: :timer.minutes(90)

  defp run(scenario, env) do
    root = LagrangeHost.demo_root()
    config = LagrangeHost.load(root)

    runner = fn exe, args, opts ->
      opts = Keyword.update(opts, :env, env, &(env ++ &1))
      System.cmd(System.find_executable(exe) || exe, args, opts)
    end

    case LagrangeHost.Molecule.run(config, root, scenario, runner: runner) do
      :ok -> :ok
      {:error, step, out} -> flunk("#{step} failed:\n#{out}")
    end
  end

  @tag scenario: ["deployment/FR-364/S1", "deployment/FR-364/S2", "deployment/FR-364/S3"]
  test "two products send through one relay: each signs its own domain and is refused the other's, and the alerts follow the relay" do
    run("mail", [])
  end

  @tag scenario: "deployment/FR-364/S4"
  test "a host whose vars do not set lagrange_mail gets no package, unit, key, check or login" do
    run("default", [{"LAGRANGE_ROLE", "mail"}])
  end
end
