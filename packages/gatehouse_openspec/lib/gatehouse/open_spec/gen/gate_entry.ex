defmodule Gatehouse.OpenSpec.Gen.GateEntry do
  @moduledoc """
  A `lagrange-lane-gate` entry (`mix lagrange.gen.gate_entry`): a test file
  that drives the gate script with its stub bins and fails until the new gate
  word's run is asserted, plus the printed `case` arm to add to the script.
  The script itself is never edited by a generator.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Gen

  @doc false
  def plan(name, opts) do
    key = Gen.snake(name)
    word = Gen.kebab(name)

    with {:ok, [id]} <- Gen.ids("deployment", 1, opts) do
      {:ok,
       %{
         files: [
           {"packages/lagrange_host/test/loop_host_lane_gate_#{key}_test.exs",
            test(key, word, id)}
         ],
         left: [
           "lagrange-lane-gate: add the arm `#{word}:*) focus=\"$(#{key}_of \"${gate#*:}\")\" || exit 2 ;;` next to `files:*` in the gate dispatch, its usage line and its header comment",
           "the test: the bundle, the stub mix and the one summary line the gate prints",
           "write requirement #{id} in your change spec and key it in contract.yaml",
           "the entry reaches the hosts by a `loop_host` converge"
         ],
         spec:
           if(opts[:change],
             do:
               {"openspec/changes/#{opts[:change]}/specs/deployment/spec.md",
                Gen.requirement(
                  id,
                  "the lane gate runs #{word}",
                  "`lagrange-lane-gate REPO #{word}:ARG` SHALL run TODO and print one summary line."
                )}
           )
       }, [id]}
    end
  end

  defp test(key, word, id) do
    """
    # protects: `lagrange-lane-gate REPO #{word}:ARG` TODO (#{id})
    defmodule LagrangeHost.LoopHostLaneGate#{Gen.camel(key)}Test do
      use ExUnit.Case, async: true

      @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
      @moduletag timeout: 120_000

      @gate Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-lane-gate")

      @tag scenario: "#{id}/S1"
      test "the #{word} gate runs and prints one summary line" do
        assert File.exists?(@gate)
        flunk("body not written: #{id}/S1")
      end
    end
    """
  end
end
