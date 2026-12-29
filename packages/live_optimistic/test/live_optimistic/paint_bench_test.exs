defmodule LiveOptimistic.PaintBenchTest do
  # guards: the shell paints, opens offline and wipes in a real browser within its targets
  use ExUnit.Case, async: false

  @moduletag :benchmark
  @bench Path.expand("../../bench/paint.mjs", __DIR__)

  @tag scenario: [
         "web-shell/FR-1955/S1",
         "web-shell/FR-1955/S2",
         "web-shell/FR-1955/S3",
         "web-shell/FR-1958/S1",
         "web-shell/FR-1958/S2",
         "web-shell/FR-1960/S2",
         "web-shell/FR-1960/S3"
       ]
  test "press, visited navigation, back and offline open paint within their targets" do
    node = System.find_executable("node") || flunk("node is not on PATH")
    {output, status} = System.cmd(node, [@bench], stderr_to_stdout: true)

    assert status == 0, output
  end
end
