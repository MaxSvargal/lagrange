defmodule Lagrange.EnvWithoutKitTest do
  @moduledoc "`Lagrange.Env` compiled for `:test` on a node without the test kit (`testing/FR-2073`)."
  # protects: testing/FR-2073 a node without the test kit reads the OS variables
  use ExUnit.Case, async: true

  @tag scenario: "testing/FR-2073/S1"
  test "the test build reads the OS variables when the test kit is not loadable" do
    beam = :code.which(Lagrange.Env)
    {:ok, {_, [imports: imports]}} = :beam_lib.chunks(beam, [:imports])
    assert {LagrangeTestKit.Env, :overrides, 0} in imports

    elixir = Path.expand("../../bin/elixir", to_string(:code.lib_dir(:elixir)))

    probe = """
    false = Code.ensure_loaded?(LagrangeTestKit.Env)
    IO.puts(Lagrange.Env.get("LAGRANGE_ENV_PROBE", "unset"))
    IO.puts(Lagrange.Env.all()["LAGRANGE_ENV_PROBE"])
    IO.inspect(Lagrange.Env.child())
    IO.inspect({Lagrange.Env.get("LAGRANGE_ENV_EMPTY"), Lagrange.Env.all()["LAGRANGE_ENV_EMPTY"]})
    """

    assert {"from-os\nfrom-os\n[]\n{nil, nil}\n", 0} =
             System.cmd(elixir, ["-pa", Path.dirname(to_string(beam)), "-e", probe],
               env: [{"LAGRANGE_ENV_PROBE", "from-os"}, {"LAGRANGE_ENV_EMPTY", ""}],
               stderr_to_stdout: true
             )
  end
end
