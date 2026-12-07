defmodule LagrangeHost.MaskedServicesTest do
  @moduledoc """
  The base role's desktop daemons end masked with none of them failed, and a second converge
  changes nothing (`deployment/FR-033`). `systemctl` is a stub that keeps each unit's state in a
  file. The `systemd_service` task needs a running systemd, so `systemctl mask --now` stands in for
  it, and a unit's third field is the state its stop leaves it in.
  """
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @role Path.join(LagrangeHost.package_roles(), "base")

  defp masked_services,
    do:
      YamlElixir.read_from_file!(Path.join(@role, "defaults/main.yml"))[
        "lagrange_masked_services"
      ]

  defp tasks_without_systemd do
    @role
    |> Path.join("tasks/masked_services.yml")
    |> YamlElixir.read_from_file!()
    |> Enum.map(fn
      %{"ansible.builtin.systemd_service" => _} = task ->
        task
        |> Map.delete("ansible.builtin.systemd_service")
        |> Map.put("ansible.builtin.command", %{
          "argv" => ["systemctl", "mask", "--now", "{{ item }}"]
        })
        |> Map.put("changed_when", "lagrange_masked_result.stdout == 'changed'")

      task ->
        task
    end)
    |> JSON.encode!()
  end

  defp host(dir, failed, opts \\ []) do
    units = Path.join(dir, "units")
    bin = Path.join(dir, "bin")
    File.mkdir_p!(units)
    File.mkdir_p!(bin)

    states = Keyword.get(opts, :states, %{})

    for unit <- masked_services(),
        do:
          File.write!(
            Path.join(units, unit),
            Map.get_lazy(states, unit, fn ->
              "masked #{if unit in failed, do: "failed", else: "inactive"}\n"
            end)
          )

    reset =
      if Keyword.get(opts, :clears, true),
        do: ~S{printf '%s inactive\n' "$(cut -d' ' -f1 "$f")" > "$f"},
        else: ":"

    errors = Path.join(dir, "reset-errors")

    File.write!(
      errors,
      Enum.map_join(Keyword.get(opts, :reset_errors, %{}), fn {unit, msg} ->
        "#{unit} #{msg}\n"
      end)
    )

    File.write!(Path.join(bin, "systemctl"), """
    #!/bin/sh
    cmd=$1; shift
    echo "$cmd $*" >> #{log(dir)}
    rc=0
    for u; do
      case $u in -*) continue ;; esac
      f=#{units}/$u
      case $cmd in
        is-enabled) cut -d' ' -f1 "$f" ;;
        is-active) cut -d' ' -f2 "$f" ;;
        reset-failed)
          msg=$(sed -n "s/^$u //p" #{errors})
          if [ -n "$msg" ]; then
            echo "Failed to reset failed state of unit $u: $msg" >&2; rc=1
          else
            #{reset}
          fi ;;
        mask)
          read e a s < "$f"
          n=$a; [ "$a" = active ] && n=${s:-inactive}
          echo "masked $n" > "$f"
          [ "$e $a" = "masked $n" ] || echo changed ;;
      esac
    done
    exit $rc
    """)

    File.chmod!(Path.join(bin, "systemctl"), 0o755)
    File.write!(log(dir), "")
  end

  defp converge(dir, flags \\ []) do
    File.write!(Path.join(dir, "tasks.yml"), tasks_without_systemd())

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      vars_files:
        - #{@role}/defaults/main.yml
      tasks:
        - ansible.builtin.import_tasks: tasks.yml
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml) ++ flags,
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp log(dir), do: Path.join(dir, "systemctl.log")

  defp resets(dir),
    do:
      dir
      |> log()
      |> File.read!()
      |> String.split("\n")
      |> Enum.filter(&(&1 =~ ~r/^reset-failed /))

  defp state(dir, unit), do: File.read!(Path.join([dir, "units", unit]))

  defp changed(out) do
    [_, n] = Regex.run(~r/localhost\s+: ok=\d+\s+changed=(\d+)/, out)
    String.to_integer(n)
  end

  test "the firmware refresh timer is masked before the service it fires" do
    services = masked_services()
    timer = Enum.find_index(services, &(&1 == "fwupd-refresh.timer"))
    assert timer
    assert timer < Enum.find_index(services, &(&1 == "fwupd-refresh.service"))
  end

  test "a daemon that failed before its mask no longer shows as failed, and a second converge changes nothing",
       %{tmp_dir: dir} do
    host(dir, ["fwupd-refresh.service", "upower.service"])

    {out, status} = converge(dir)

    assert status == 0, out
    assert resets(dir) == ["reset-failed fwupd-refresh.service upower.service"]
    assert state(dir, "fwupd-refresh.service") == "masked inactive\n"
    assert changed(out) == 1

    {out, status} = converge(dir)

    assert status == 0, out
    assert length(resets(dir)) == 1
    assert changed(out) == 0
  end

  test "a timer its stop leaves failed is reset with the service that failed before",
       %{tmp_dir: dir} do
    host(dir, [],
      states: %{
        "fwupd-refresh.timer" => "enabled active failed\n",
        "fwupd-refresh.service" => "static failed\n"
      }
    )

    {out, status} = converge(dir)

    assert status == 0, out
    assert resets(dir) == ["reset-failed fwupd-refresh.timer fwupd-refresh.service"]
    assert state(dir, "fwupd-refresh.timer") == "masked inactive\n"
    assert changed(out) == 2

    {out, status} = converge(dir)

    assert status == 0, out
    assert length(resets(dir)) == 1
    assert changed(out) == 0
  end

  test "a host with no failed daemon runs no reset", %{tmp_dir: dir} do
    host(dir, [])

    {out, status} = converge(dir)

    assert status == 0, out
    assert resets(dir) == []
    assert changed(out) == 0
  end

  test "--check leaves a failed daemon as it is and reports no change", %{tmp_dir: dir} do
    host(dir, ["fwupd-refresh.service"])

    {out, status} = converge(dir, ["--check"])

    assert status == 0, out
    assert resets(dir) == []
    assert state(dir, "fwupd-refresh.service") == "masked failed\n"
    assert changed(out) == 0
  end

  describe "sandbox/FR-1564/S1" do
    @describetag scenario: "sandbox/FR-1564/S1"

    test "a unit masked before systemd ever loaded it does not fail the reset", %{tmp_dir: dir} do
      host(dir, [],
        states: %{"upower.service" => "disabled inactive\n"},
        reset_errors: %{"upower.service" => "Unit upower.service not loaded."}
      )

      {out, status} = converge(dir)

      assert status == 0, out
      assert resets(dir) == ["reset-failed upower.service"]
      assert state(dir, "upower.service") == "masked inactive\n"

      {out, status} = converge(dir)

      assert status == 0, out
      assert changed(out) == 0
    end

    test "any other reset error still fails the converge", %{tmp_dir: dir} do
      host(dir, [],
        states: %{"upower.service" => "disabled inactive\n"},
        reset_errors: %{"upower.service" => "Access denied"}
      )

      {out, status} = converge(dir)

      refute status == 0, out
      assert out =~ "Access denied"
    end
  end

  test "the read-back fails while a masked daemon still shows as failed", %{tmp_dir: dir} do
    host(dir, ["fwupd-refresh.service"], clears: false)

    {out, status} = converge(dir)

    refute status == 0, out
    assert out =~ ~r/TASK \[Read-back, each is masked and none is failed\] \**\nfatal:/
  end
end
