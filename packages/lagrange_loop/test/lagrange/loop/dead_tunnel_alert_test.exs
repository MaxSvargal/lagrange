defmodule Lagrange.Loop.DeadTunnelAlertTest do
  # protects: deployment/FR-2210 a dead tunnel is one alert in the orchestrator's inbox within ten minutes: the host's own
  # probe and collector run against stubs of curl and systemctl, and the timers of both roles bound the time
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HealthPass, Inbox}

  @roles Path.expand("../../../../lagrange_host/priv/ansible/roles", __DIR__)
  @unit "lagrange-egress-probe.service"
  # The wall of one health pass that works; `deployment/FR-2637` has it finish in seconds.
  @pass_s 60

  @curl ~S"""
  #!/bin/bash
  case " $* " in *" --proxy "*) printf '401 0.190'; exit 0 ;; esac
  case "${*: -1}" in
    */healthcheck*)
      [ -e "$STUB/tunnel" ] && printf '{"delay":230}\n200' || printf '{"message":"connection refused"}\n503' ;;
    *) printf '{"providers":{"exit":{"vehicleType":"File","proxies":[{"name":"exit-130"}]}}}\n200' ;;
  esac
  """

  @systemctl ~S"""
  #!/bin/bash
  case " $* " in
    *" --failed "*) [ ! -e "$STUB/failed" ] || echo "lagrange-egress-probe.service loaded failed failed One probe" ;;
  esac
  """

  defp probe(dir, env) do
    {_out, status} =
      System.cmd(
        Path.join(@roles, "egress_proxy/files/lagrange-egress-probe"),
        ~w(--proxy http://127.0.0.1:9 --controller #{dir}/none.sock --url https://api.example/v1/messages
           --alive 100-402/404-599 --out #{dir}/status),
        env: env
      )

    if status == 0,
      do: File.rm(Path.join(dir, "failed")),
      else: File.touch!(Path.join(dir, "failed"))
  end

  defp pass(root, dir, env) do
    units = Path.join(dir, "units")

    {_out, 0} =
      System.cmd(Path.join(@roles, "loop_host/files/lagrange-health-units"), [units], env: env)

    HealthPass.run(root, log: Path.join(dir, "decisions.tsv"), units: units, config: [])
    for item <- Inbox.items(root), item.key == "alert:unit:system:" <> @unit, do: item
  end

  @tag scenario: "deployment/FR-2210/S5"
  test "a dead tunnel is one alert naming it, and a tunnel that is back closes it", %{dir: dir} do
    root = repo!(dir, %{})

    for {name, body} <- [{"curl", @curl}, {"systemctl", @systemctl}, {"ps", "#!/bin/bash\n"}] do
      File.write!(Path.join(dir, name), body)
      File.chmod!(Path.join(dir, name), 0o755)
    end

    env = [
      {"STUB", dir},
      {"LAGRANGE_CURL", Path.join(dir, "curl")},
      {"LAGRANGE_SYSTEMCTL", Path.join(dir, "systemctl")},
      {"LAGRANGE_PS", Path.join(dir, "ps")},
      {"LAGRANGE_PROC", Path.join(dir, "proc")},
      {"LAGRANGE_MIRROR_ROOT", Path.join(dir, "mirrors")},
      {"LAGRANGE_MIX_CONF", Path.join(dir, "mix.env")},
      {"LAGRANGE_UNIT_LOGS", "#{@unit}=#{dir}/status"}
    ]

    File.touch!(Path.join(dir, "tunnel"))
    probe(dir, env)
    assert pass(root, dir, env) == []

    File.rm!(Path.join(dir, "tunnel"))

    for _ <- 1..2 do
      probe(dir, env)
      assert [%{kind: "alert", addressee: "orchestrator"} = item] = pass(root, dir, env)
      assert item.reason =~ ~r/egress degraded \d+ exit\/exit-130/
    end

    File.touch!(Path.join(dir, "tunnel"))
    probe(dir, env)
    assert pass(root, dir, env) == []
  end

  @tag scenario: "deployment/FR-2210/S5"
  test "the timers bring it there within ten minutes" do
    # The probe's wait and wall, the pass that was under way, the wait after it and the pass that finds it.
    worst =
      minutes("egress_proxy/defaults/main.yml", ~r/^lagrange_egress_probe_every: (\d+)min$/m) +
        minutes(
          "egress_proxy/templates/lagrange-egress-probe.service.j2",
          ~r/^TimeoutStartSec=(\d+)min$/m
        ) +
        minutes("loop_host/defaults/main.yml", ~r/^lagrange_health_every: (\d+)min$/m) +
        2 * @pass_s

    assert worst <= 600
  end

  defp minutes(file, setting) do
    [_, minutes] = Regex.run(setting, File.read!(Path.join(@roles, file)))
    String.to_integer(minutes) * 60
  end
end
