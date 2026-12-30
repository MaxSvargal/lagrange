defmodule LagrangeHost.LoopHostTimerSpreadTest do
  # protects: deployment/FR-12291 by the role's defaults no two heavy timers of a loop host may start in one minute
  # of a day, their random delay included, and a random delay is the same at every start
  use ExUnit.Case, async: true

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @heavy ~w(hourly-canary git-maintain disk-keeper green-full deps-drift seat-prune scratch@ waste review-daily
            review-weekly)

  # The lines a heavy timer's [Timer] section holds, its schedule filled in from the defaults.
  defp timers do
    {:ok, defaults} = YamlElixir.read_from_file(Path.join(@role, "defaults/main.yml"))
    sweep = File.read!(Path.join(@role, "tasks/disk_io.yml"))
    [_, sweep] = String.split(sweep, "name: lagrange-gl-sweep.timer")

    templates =
      for name <- @heavy,
          do: {name, File.read!(Path.join(@role, "templates/lagrange-#{name}.timer.j2"))}

    for {name, text} <- [{"gl-sweep", sweep} | templates] do
      [_, var] = Regex.run(~r/^\s*OnCalendar=\{\{ (\w+) \}\}$/m, text)

      delay =
        case Regex.run(~r/^\s*RandomizedDelaySec=(\d+)min$/m, text) do
          [_, minutes] -> String.to_integer(minutes)
          nil -> refute(text =~ "RandomizedDelaySec", name) || 0
        end

      {name, Map.fetch!(defaults, var), delay, text}
    end
  end

  # The minutes of a day the timer may start in, on a host `offset` hours ahead of UTC.
  defp minutes(schedule, delay, offset) do
    [_, hour, minute] =
      Regex.run(~r{^(?:\w+ )?\*-\*-\* (\*|\d\d):(\d\d):00( UTC)?$}, calendar(schedule))
      |> Enum.take(3)

    hours = if hour == "*", do: 0..23, else: [String.to_integer(hour)]
    ahead = if String.ends_with?(schedule, " UTC"), do: offset, else: 0

    for h <- hours, m <- 0..delay, into: MapSet.new() do
      rem((h + ahead) * 60 + String.to_integer(minute) + m, 24 * 60)
    end
  end

  defp calendar("hourly"), do: "*-*-* *:00:00"
  defp calendar(schedule), do: schedule

  @tag scenario: "deployment/FR-12291/S1"
  test "no two heavy timers may start in one minute, in UTC or in Moscow time" do
    for offset <- [0, 3] do
      starts =
        for {name, schedule, delay, _} <- timers(), do: {name, minutes(schedule, delay, offset)}

      shared =
        for {a, at} <- starts,
            {b, others} <- starts,
            a < b,
            not MapSet.disjoint?(at, others),
            do: {a, b}

      assert shared == []
    end
  end

  @tag scenario: "deployment/FR-12291/S2"
  test "a heavy timer with a random delay keeps the same one" do
    delayed = for {name, _, delay, text} <- timers(), delay > 0, do: {name, text}
    assert delayed != []

    for {name, text} <- delayed,
        do: assert(text =~ ~r/^\s*FixedRandomDelay=true$/m, name)
  end
end
