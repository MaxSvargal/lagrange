# protects: deployment/FR-9180 a forward target the collector names past its bound is one person alert per mirror and target
defmodule Lagrange.Loop.HealthPass.ForwardTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Loop.HealthPass
  alias Lagrange.Loop.HealthPass.Units

  @url "gate@10.0.0.2:/srv/git/resher.git"

  @tag scenario: "deployment/FR-9180/S3"
  test "each forward-host line is a person alert naming the mirror, the target and the streak", %{
    tmp_dir: dir
  } do
    rows = [
      {"", []},
      {"resher 3 1797148800 #{@url}\n", ["forward:refused:resher:#{@url}"]},
      {"resher 3 1797148800 #{@url}\nlagrange 1 1797140000 #{@url}\n",
       ["forward:refused:lagrange:#{@url}", "forward:refused:resher:#{@url}"]},
      {"resher three 1797148800 #{@url}\nshort line\n", []}
    ]

    for {text, keys} <- rows do
      File.write!(Path.join(dir, "forward-host.txt"), text)

      found =
        for f <- Units.findings(dir, DateTime.utc_now(), HealthPass.limits()),
            String.starts_with?(f.key, "forward:"),
            do: f

      assert found |> Enum.map(& &1.key) |> Enum.sort() == keys, inspect(text)
      assert Enum.all?(found, &(&1.person and &1.cause =~ "refused" and &1.act =~ "forward.log"))
    end

    File.write!(Path.join(dir, "forward-host.txt"), "resher 3 1797148800 #{@url}\n")
    [alert] = Units.findings(dir, DateTime.utc_now(), HealthPass.limits())
    assert alert.cause =~ "refused 3 times in a row since 2026-12-13T08:00:00Z"
  end
end
