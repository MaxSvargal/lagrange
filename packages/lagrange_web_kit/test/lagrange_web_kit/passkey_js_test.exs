defmodule LagrangeWebKit.PasskeyJSTest do
  # guards: the passkey ceremonies both apps' hooks import hold to their node tests
  use ExUnit.Case, async: true

  @passkey Path.expand("../../assets/js/passkey", __DIR__)

  test "the passkey modules' node tests pass" do
    node = System.find_executable("node") || flunk("node is not on PATH")
    files = Path.wildcard(Path.join(@passkey, "*.test.js"))

    assert length(files) == 3

    {output, status} = System.cmd(node, ["--test" | files], stderr_to_stdout: true)

    assert status == 0, output
  end
end
