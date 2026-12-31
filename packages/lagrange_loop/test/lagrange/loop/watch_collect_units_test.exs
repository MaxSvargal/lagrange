defmodule Lagrange.Loop.WatchCollectUnitsTest do
  # protects: coding-loop/FR-662 the watch records and resets the loop's
  # failed units that ended, leaves a live one alone, and the status counts
  # only exits other than the outcome codes.
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.Status
  alias Lagrange.Loop.Store.Event

  # A `systemctl` that lists `units` (name, main pid, exit) as failed, shows
  # each one's pid and exit, and records each `reset-failed`; a
  # `systemd-run` so the watch starts in units.
  defp fakes(dir, units) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    list = Enum.map_join(units, "", fn {u, _, _} -> "#{u} loaded failed failed loop\\n" end)

    shows =
      Enum.map_join(units, "", fn {u, pid, code} ->
        "  *show*#{u}*) printf 'MainPID=#{pid}\\nExecMainStatus=#{code}\\n' ;;\n"
      end)

    script!(bin, "systemctl", """
    case "$*" in
      *Version*) echo 255 ;;
      *list-units*) printf '#{list}' ;;
      *reset-failed*) printf '%s\\n' "$*" >> "$(dirname "$0")/systemctl.resets" ;;
    #{shows}esac
    """)

    script!(bin, "systemd-run", "exit 0\n")
    bin
  end

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp resets(bin) do
    case File.read(Path.join(bin, "systemctl.resets")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp ended(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "unit_ended")
    |> Ash.read!()
    |> Map.new(&{&1.data["unit"], &1.data})
  end

  defp path(bin), do: bin <> ":" <> System.get_env("PATH", "")

  @tag scenario: "coding-loop/FR-662/S2"
  test "an ended unit is recorded by its outcome and reset", %{dir: dir} do
    root = repo!(dir, %{})

    bin =
      fakes(dir, [
        {"lagrange-answer-8e4b99c8.service", 0, 12},
        {"lagrange-loop-f7b87c9b.service", 0, 1}
      ])

    tick(root, start: :unit, path: path(bin))

    assert %{
             "lagrange-answer-8e4b99c8" => %{
               "code" => 12,
               "outcome" => "stalled",
               "run" => "8e4b99c8"
             },
             "lagrange-loop-f7b87c9b" => %{"code" => 1, "outcome" => "crash", "run" => "f7b87c9b"}
           } = ended(root)

    assert Enum.sort(resets(bin)) == [
             "--user reset-failed lagrange-answer-8e4b99c8.service",
             "--user reset-failed lagrange-loop-f7b87c9b.service"
           ]

    [day, _total] = Status.health_metrics(root, 1, DateTime.utc_now())
    assert day["failed_units"] == 1
  end

  @tag scenario: "coding-loop/FR-12477/S1"
  test "a failed unit nobody names becomes an inbox item with its reason and is reset", %{
    dir: dir
  } do
    root = repo!(dir, %{})

    bin =
      fakes(dir, [
        {"lagrange-redeliver-385ad671.service", 0, "12\nResult=exit-code"},
        {"lagrange-answer-8e4b99c8.service", 0, 12}
      ])

    tick(root, start: :unit, path: path(bin))

    assert [item] = items(root)
    assert item.key == "unit_failed:lagrange-redeliver-385ad671"
    assert item.reason =~ "result exit-code, exit status 12"
    assert %{"outcome" => "crash"} = ended(root)["lagrange-redeliver-385ad671"]
    assert "--user reset-failed lagrange-redeliver-385ad671.service" in resets(bin)
  end

  defp items(root) do
    Lagrange.Loop.Store.Item
    |> Ash.Query.filter(repo_root == ^root and contains(key, "unit_failed:"))
    |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-662/S3"
  test "a failed-listed unit whose main pid is live is left alone", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir, [{"lagrange-loop-0a1b2c3d.service", 4242, 0}])

    tick(root, start: :unit, path: path(bin))

    assert resets(bin) == []
    assert ended(root) == %{}
  end

  test "a failed service unit installed on disk is left alone", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir, [{"lagrange-loop-resher.service", 0, "1\nTransient=no"}])

    tick(root, start: :unit, path: path(bin))

    assert resets(bin) == []
    assert ended(root) == %{}
  end

  @tag scenario: "coding-loop/FR-662/S2"
  test "an orphaned unit that ended on an outcome code is not a failed unit, one gone with its exit is",
       %{dir: dir} do
    root = repo!(dir, %{})

    for {unit, status} <- [
          {"lagrange-loop-1", "12"},
          {"lagrange-loop-2", "1"},
          {"lagrange-loop-3", "0"}
        ] do
      Ash.create!(
        Event,
        %{repo_root: root, kind: "orphaned", data: %{"unit" => unit, "status" => status}},
        action: :record
      )
    end

    [day, _total] = Status.health_metrics(root, 1, DateTime.utc_now())
    assert day["failed_units"] == 2
  end
end
