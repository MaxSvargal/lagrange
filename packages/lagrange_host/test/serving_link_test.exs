defmodule LagrangeHost.ServingLinkTest do
  @moduledoc "The serving link task reports no change once the link goes through the deployed directory."
  use ExUnit.Case, async: true

  @moduletag :local_play

  # guards: storage's serving link reporting a change on each run of a host with a release (rehearsal logs 41 to 44)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @tasks Path.join(LagrangeHost.package_roles(), "storage/tasks/release_layout.yml")
  @link_tasks [
    "Where the serving link points",
    "Whether the link already goes through the deployed directory",
    "The serving link goes through the deployed directory"
  ]

  setup %{tmp_dir: dir} do
    deployed = Path.join(dir, "deployed")
    File.mkdir_p!(Path.join(deployed, "demo-1/bin"))
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mv"), """
    #!/bin/sh
    shift
    rm -f -- "$2" && exec /bin/mv -- "$1" "$2"
    """)

    File.chmod!(Path.join(bin, "mv"), 0o755)
    %{deployed: deployed, serving: Path.join(dir, "current"), bin: bin}
  end

  defp converge(%{tmp_dir: dir, deployed: deployed, serving: serving, bin: bin}) do
    tasks = @tasks |> YamlElixir.read_from_file!() |> Enum.filter(&(&1["name"] in @link_tasks))
    assert length(tasks) == length(@link_tasks)

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{lagrange_serving_link: serving, lagrange_deployed_dir: deployed},
          tasks: tasks
        }
      ])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, 0} =
      LagrangeHost.LocalPlay.cmd(
        ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
          ["-c", "local", "play.yml"],
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"PATH", bin <> ":" <> System.get_env("PATH")}
        ]
      )

    [_, changed] = Regex.run(~r/changed=(\d+)/, out)
    {String.to_integer(changed), out}
  end

  test "a link already through the deployed directory reports no change with a release installed",
       %{deployed: deployed, serving: serving} = context do
    File.ln_s!("demo-1", Path.join(deployed, "current"))
    File.ln_s!(Path.join(deployed, "current"), serving)

    {changed, out} = converge(context)

    assert changed == 0, out
    assert File.read_link!(serving) == Path.join(deployed, "current")
  end

  test "a link straight at a release moves through the deployed directory",
       %{deployed: deployed, serving: serving} = context do
    File.ln_s!("demo-1", Path.join(deployed, "current"))
    File.ln_s!(Path.join(deployed, "demo-1"), serving)

    {changed, out} = converge(context)

    assert changed == 1, out
    assert File.read_link!(serving) == Path.join(deployed, "current")
  end
end
