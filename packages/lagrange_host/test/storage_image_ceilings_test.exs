defmodule LagrangeHost.StorageImageCeilingsTest do
  @moduledoc """
  A converge does not promise more image space than the disk can back (`deployment/FR-2230`).
  Runs the storage role's `image_ceilings.yml` under LocalPlay with a `df` double.
  """
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  describe "deployment/FR-2230/S1" do
    @describetag scenario: "deployment/FR-2230/S1"

    test "ceilings that no image backs yet and the disk cannot hold are refused", %{tmp_dir: dir} do
      {out, status} = check(dir, 40, [])

      assert status != 0, out
      assert out =~ "60 GB", out
      assert out =~ "40 GB free", out
      assert out =~ "floor of 10 GB", out
      assert File.ls!(Path.join(dir, "images")) == []
    end

    test "only the part of a ceiling above the present size counts", %{tmp_dir: dir} do
      {out, status} = check(dir, 25, ~w(a.img))

      assert status != 0, out
      assert out =~ "40 GB", out
    end
  end

  describe "deployment/FR-2230/S2" do
    @describetag scenario: "deployment/FR-2230/S2"

    test "images that exist at their ceilings add nothing", %{tmp_dir: dir} do
      {out, status} = check(dir, 13, ~w(a.img b.img c.img))

      assert status == 0, out
    end

    test "a floor of zero lifts the refusal", %{tmp_dir: dir} do
      {out, status} = check(dir, 60, [], %{"lagrange_image_floor_gb" => 0})

      assert status == 0, out
    end
  end

  defp check(dir, free_gb, existing, extra \\ %{}) do
    bin = Path.join(dir, "bin")
    images = Path.join(dir, "images")
    File.mkdir_p!(bin)
    File.mkdir_p!(images)
    File.write!(Path.join(bin, "df"), "#!/bin/sh\nprintf 'Avail\\n %sG\\n' #{free_gb}\n")
    File.chmod!(Path.join(bin, "df"), 0o755)

    for name <- existing do
      {_, 0} = System.cmd("truncate", ["-s", "20G", Path.join(images, name)])
    end

    list =
      for name <- ~w(a.img b.img c.img),
          do: %{"image" => Path.join(images, name), "size_gb" => 20}

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars:
            Map.merge(
              %{"lagrange_ceiling_images" => list, "lagrange_ceiling_probe" => images},
              extra
            ),
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "storage",
                "tasks_from" => "image_ceilings"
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
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end
end
