defmodule LagrangeHost.HostScriptsExecutableTest do
  @moduledoc "Every script the host tasks run carries the executable bit (`deployment/FR-269/S1`)."
  use ExUnit.Case, async: true

  @moduletag scenario: "deployment/FR-269/S1"

  test "every script with a shebang under priv/bin is executable" do
    bin = Path.join(LagrangeHost.priv(), "bin")

    not_executable =
      for name <- File.ls!(bin),
          path = Path.join(bin, name),
          File.regular?(path),
          String.starts_with?(File.read!(path), "#!"),
          Bitwise.band(File.stat!(path).mode, 0o111) == 0,
          do: name

    assert not_executable == []
  end
end
