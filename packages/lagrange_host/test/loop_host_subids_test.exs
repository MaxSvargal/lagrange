# protects: the loop owner and each pool user (deployment/FR-9344) get a subordinate id range of at least 65536 that overlaps no other, an existing range is kept, and a range too small to use is refused instead of widened (deployment/FR-252/S1)
defmodule LagrangeHost.LoopHostSubidsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  # `usermod --add-subuids S-E account` appends what the real one writes.
  @usermod """
  #!/bin/sh
  echo "$@" >> "$STUB_LOG"
  case "$1" in
    --add-subuids) file="$SUBUID" ;;
    --add-subgids) file="$SUBGID" ;;
  esac
  start=${2%-*}; end=${2#*-}
  echo "$3:$start:$((end - start + 1))" >> "$file"
  """

  defp converge(dir, owner, subuid, subgid, pool \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "usermod"), @usermod)
    File.chmod!(Path.join(bin, "usermod"), 0o755)

    uid = Path.join(dir, "subuid")
    gid = Path.join(dir, "subgid")
    if subuid, do: File.write!(uid, subuid), else: File.rm(uid)
    if subgid, do: File.write!(gid, subgid), else: File.rm(gid)
    File.write!(Path.join(dir, "usermod.log"), "")
    run(dir, owner, bin, uid, gid, pool)
  end

  defp run(dir, owner, bin, uid, gid, pool \\ []) do
    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_loop_owner" => %{"name" => owner},
            "lagrange_loop_pool_users" => pool,
            "lagrange_subuid_file" => uid,
            "lagrange_subgid_file" => gid
          },
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "loop_host",
                "tasks_from" => "subids.yml"
              }
            }
          ]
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
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"STUB_LOG", Path.join(dir, "usermod.log")},
        {"SUBUID", uid},
        {"SUBGID", gid},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp calls(dir),
    do: dir |> Path.join("usermod.log") |> File.read!() |> String.split("\n", trim: true)

  describe "deployment/FR-252/S1" do
    @describetag scenario: "deployment/FR-252/S1"

    test "a missing range is added above every range and kept on the next converge",
         %{tmp_dir: dir} do
      existing = "dev1:300000:65536\nsomeone:365536:4096\n"
      {out, 0} = converge(dir, "dev2", existing, existing)

      assert calls(dir) == [
               "--add-subuids 369632-435167 dev2",
               "--add-subgids 369632-435167 dev2"
             ],
             out

      bin = Path.join(dir, "bin")
      {out, 0} = run(dir, "dev2", bin, Path.join(dir, "subuid"), Path.join(dir, "subgid"))

      assert length(calls(dir)) == 2, out
    end

    test "no file yet starts at the floor", %{tmp_dir: dir} do
      {out, 0} = converge(dir, "dev1", nil, nil)

      assert Enum.take(calls(dir), 1) == ["--add-subuids 200000-265535 dev1"], out
    end

    test "a range under 65536 ids is refused, naming the account, and nothing is added", %{
      tmp_dir: dir
    } do
      {out, status} = converge(dir, "dev1", "dev1:100000:1000\n", "dev1:100000:65536\n")

      assert status != 0
      assert out =~ "dev1 short 1000", out
      assert calls(dir) == []
    end
  end

  describe "deployment/FR-9344/S1" do
    @describetag scenario: "deployment/FR-9344/S1"

    # On 178 on 2026-12-15 dev1bel, dev2bel and dev3bel had no range, so no rootless engine.
    test "each pool user gets a range of its own after the loop owner's", %{tmp_dir: dir} do
      {out, 0} =
        converge(dir, "gate", "gate:200000:65536\n", "gate:200000:65536\n", ~w(dev1 dev2))

      assert calls(dir) == [
               "--add-subuids 265536-331071 dev1",
               "--add-subuids 331072-396607 dev2",
               "--add-subgids 265536-331071 dev1",
               "--add-subgids 331072-396607 dev2"
             ],
             out
    end
  end
end
