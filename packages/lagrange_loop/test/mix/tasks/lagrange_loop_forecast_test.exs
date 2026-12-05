# protects: the forecast verb prints the kept forecast and changes no state (coding-loop/FR-936)
defmodule Mix.Tasks.LagrangeLoopForecastTest do
  use Lagrange.Loop.Case, async: false, reason: "the verb changes the working directory"

  @forecast %{
    "computed" => "2026-12-05T10:00:00Z",
    "base" => "abc",
    "window_days" => 28,
    "forecast" => %{
      "changes" => %{
        "c" => %{
          "start" => 2.0,
          "end" => 4.0,
          "late_end" => 8.0,
          "rung" => 0,
          "rank" => 1,
          "critical" => false,
          "held" => nil,
          "reason" => nil
        }
      },
      "streams" => %{"gates" => %{"end" => 4.0}},
      "repo" => %{"end" => 4.0, "late_end" => 8.0},
      "critical" => [],
      "unplaced" => %{}
    }
  }

  defp mix_loop(root, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
  end

  defp files(root) do
    for path <- Path.wildcard(Path.join(Path.dirname(Gatehouse.Events.path(root)), "*")),
        into: %{},
        do: {path, File.read!(path)}
  end

  @tag scenario: "coding-loop/FR-936/S3"
  test "the command prints without writing", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: "- [ ] 1.1 Do it\n", meta: "status: approved\n"}})
    kept = Path.join(Path.dirname(Gatehouse.Events.path(root)), "forecast.json")
    File.mkdir_p!(Path.dirname(kept))
    File.write!(kept, JSON.encode!(@forecast))
    before = files(root)

    mix_loop(root, ["forecast", "--json"])
    assert_received {:mix_shell, :info, [json]}
    assert JSON.decode!(json) == @forecast

    mix_loop(root, ["forecast"])
    assert_received {:mix_shell, :info, [text]}
    assert text =~ "c: day 2.0 to 4.0"

    assert files(root) == before
  end
end
