# protects: deployment/FR-9344 a first start of an account's engine that the unit's own restart heals does not end the converge
defmodule LagrangeHost.LoopHostEngineFirstStartTest do
  @moduledoc """
  On 178 on 2026-12-24 the first `dockerd-rootless-setuptool.sh install` of
  dev1bel and dev2bel failed on "timeout waiting for containerd to start";
  systemd's restart brought the engine up 8 s later, after the play had ended red.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag :local_play
  @moduletag scenario: "deployment/FR-9344/S3"

  @tasks Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/tasks/docker_account.yml")
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  test "an engine that answers after the unit restarts passes the play", %{tmp_dir: dir} do
    assert {out, rc} = play(dir, answers_after: 3)
    assert rc == 0, out
  end

  test "an engine that never answers fails the play", %{tmp_dir: dir} do
    assert {out, rc} = play(dir, answers_after: :never)
    assert rc != 0, out
    assert out =~ "timeout waiting for containerd", out
  end

  defp play(dir, answers_after: n) do
    bin = Path.join(dir, "bin")
    home = Path.join(dir, "home")
    File.mkdir_p!(bin)
    File.mkdir_p!(home)
    calls = Path.join(dir, "docker.calls")
    answer = if n == :never, do: "exit 1", else: "[ $(wc -l < \"#{calls}\") -gt #{n} ] || exit 1"

    stubs = %{
      "getent" => "echo \"dev1x:x:4242:4242::#{home}:/bin/sh\"",
      "runuser" => """
      while [ "$1" != "--" ]; do shift; done; shift
      [ "$1" = env ] && shift; [ "$1" = -i ] && shift
      while case "$1" in *=*) true;; *) false;; esac; do
        case "$1" in PATH=*) ;; *) export "$1";; esac; shift
      done
      exec "$@"
      """,
      "dockerd-rootless-setuptool.sh" => """
      mkdir -p "$HOME/.config/systemd/user" && touch "$HOME/.config/systemd/user/docker.service"
      echo "failed to start containerd: timeout waiting for containerd to start" >&2; exit 1
      """,
      "systemctl" => "case \"$*\" in *is-enabled*|*start*) exit 1;; esac",
      "docker" => """
      echo >> "#{calls}"
      #{answer}
      case "$*" in *buildx*) echo v0;; *) echo "[name=rootless]";; esac
      """
    }

    for {name, body} <- stubs do
      File.write!(Path.join(bin, name), "#!/bin/sh\n" <> body <> "\n")
      File.chmod!(Path.join(bin, name), 0o755)
    end

    tasks =
      YamlElixir.read_from_file!(@tasks) |> Enum.reject(&(&1["name"] == "The user manager runs"))

    File.write!(Path.join(dir, "tasks.yml"), JSON.encode!(tasks))

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{"lagrange_loop_acct" => "dev1x"},
          tasks: [%{"ansible.builtin.include_tasks" => "tasks.yml"}]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end
end
