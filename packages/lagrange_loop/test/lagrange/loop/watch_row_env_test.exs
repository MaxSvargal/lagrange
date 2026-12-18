defmodule Lagrange.Loop.WatchRowEnvTest do
  # protects: coding-loop/FR-10173 a run unit the watch starts reads the row's env file
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Watch

  # A `systemd-run` that loads each `EnvironmentFile=` it is given, as systemd
  # does, and writes the value of `ROW_KEY` the unit would see.
  defp systemd_run!(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    path = Path.join(bin, "systemd-run")

    File.write!(path, """
    #!/bin/sh
    d=$(dirname "$0")
    while [ $# -gt 0 ] && [ "$1" != "--" ]; do
      case "$2" in EnvironmentFile=-*) f=${2#EnvironmentFile=-}; [ -r "$f" ] && . "$f" ;; esac
      shift
    done
    printf '%s' "${ROW_KEY:-}" > "$d/seen"
    """)

    File.chmod!(path, 0o755)
    bin
  end

  @tag scenario: "coding-loop/FR-10173/S1"
  test "a run unit sees a key of the row's env file", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    bin = systemd_run!(dir)
    row = Path.join(dir, "row.env")
    File.write!(row, ~s(ROW_KEY="1"\n))

    LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_ROW_ENV" => row})

    assert {:ok, "lagrange-loop-" <> _} =
             Watch.run_unit(root, ["c"], path: bin <> ":" <> System.get_env("PATH", ""))

    assert File.read!(Path.join(bin, "seen")) == "1"
  end
end
