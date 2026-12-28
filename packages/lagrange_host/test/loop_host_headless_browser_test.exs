# protects: deployment/FR-1609/S1 to S3, a row's declared headless browser is verified against its sha256 before it is unpacked, linked last, and a host without one renders no download
defmodule LagrangeHost.LoopHostHeadlessBrowserTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  # A Chrome for Testing layout: `VERSION/linux64/chrome-linux64.zip` holding `chrome-linux64/chrome`.
  defp archive!(dir, version) do
    zip = Path.join(dir, "cft/#{version}/linux64/chrome-linux64.zip")
    File.mkdir_p!(Path.dirname(zip))

    {:ok, _} =
      :zip.create(String.to_charlist(zip), [
        {~c"chrome-linux64/chrome", "#!/bin/sh\necho #{version}\n"}
      ])

    :crypto.hash(:sha256, File.read!(zip)) |> Base.encode16(case: :lower)
  end

  defp play(dir, file, vars) do
    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars:
            Map.merge(
              %{
                "lagrange_headless_base_url" => "file://" <> Path.join(dir, "cft"),
                "lagrange_headless_root" => Path.join(dir, "opt"),
                "lagrange_headless_bin" => Path.join(dir, "bin")
              },
              vars
            ),
          tasks: [
            %{
              "ansible.builtin.include_role" => %{"name" => "loop_host", "tasks_from" => file}
            }
          ]
        }
      ])
    )

    File.mkdir_p!(Path.join(dir, "bin"))
    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()}
      ]
    )
  end

  defp install(dir, version, sha256) do
    play(dir, "headless_browser_install.yml", %{
      "lagrange_headless" => %{"version" => version, "sha256" => sha256}
    })
  end

  @tag scenario: "deployment/FR-1609/S1"
  test "a pinned archive is unpacked under its versioned directory and chrome links to it, once",
       %{tmp_dir: dir} do
    sha = archive!(dir, "131.0.6778.85")

    {out, status} = install(dir, "131.0.6778.85", sha)

    assert status == 0, out
    target = Path.join(dir, "opt/chrome-131.0.6778.85/chrome-linux64/chrome")
    assert File.read!(target) =~ "131.0.6778.85"
    assert File.read_link!(Path.join(dir, "bin/chrome")) == target
    refute File.exists?(Path.join(dir, "opt/chrome-131.0.6778.85.new"))

    {out, status} = install(dir, "131.0.6778.85", sha)
    assert status == 0, out
    assert out =~ "changed=0", out
  end

  @tag scenario: "deployment/FR-1609/S2"
  test "an archive whose sha256 differs fails naming both hashes and keeps the earlier link",
       %{tmp_dir: dir} do
    {_, 0} = install(dir, "131.0.6778.85", archive!(dir, "131.0.6778.85"))
    actual = archive!(dir, "132.0.6834.83")
    expected = String.duplicate("0", 64)

    {out, status} = install(dir, "132.0.6834.83", expected)

    assert status != 0, out
    assert out =~ expected, out
    assert out =~ actual, out

    assert File.read_link!(Path.join(dir, "bin/chrome")) ==
             Path.join(dir, "opt/chrome-131.0.6778.85/chrome-linux64/chrome")

    refute File.exists?(Path.join(dir, "opt/chrome-132.0.6834.83"))
    refute File.exists?(Path.join(dir, "opt/chrome-132.0.6834.83-linux64.zip"))
  end

  @tag scenario: "deployment/FR-1609/S3"
  test "rows without headless_browser render no browser task", %{tmp_dir: dir} do
    {out, status} =
      play(dir, "headless_browser.yml", %{
        "lagrange_loop_repos" => [%{"name" => "demo", "assets" => "assets"}]
      })

    assert status == 0, out
    refute out =~ "headless_browser_install.yml", out
    refute out =~ "The browser archive", out
    assert out =~ ~r/The unpacker of the browser archives\] \*+\s+skipping/, out
    refute File.exists?(Path.join(dir, "opt")), out
  end

  # A browser as one account sees it: the exit codes of its starts, in order, the last one kept.
  defp start(dir, exits) do
    chrome = Path.join(dir, "chrome")
    File.write!(Path.join(dir, "exits"), Enum.join(exits, "\n") <> "\n")

    File.write!(chrome, """
    #!/bin/sh
    echo start >> "#{dir}/starts"
    n=$(wc -l < "#{dir}/starts")
    exit "$(sed -n "${n}p;\\$p" "#{dir}/exits" | head -n 1)"
    """)

    as = Path.join(dir, "as")
    File.write!(as, "#!/bin/sh\nshift 4\nexec \"$@\"\n")
    File.chmod!(chrome, 0o755)
    File.chmod!(as, 0o755)

    {out, status} =
      play(dir, "headless_browser_start.yml", %{
        "lagrange_loop_as" => as,
        "lagrange_headless_start_delay" => 0,
        "lagrange_headless_browsers" => [%{"command" => chrome}],
        "lagrange_loop_passwd" => %{"results" => [%{"rc" => 0, "item" => "dev1"}]}
      })

    {out, status, dir |> Path.join("starts") |> File.read!() |> String.split() |> length()}
  end

  test "a start that hits its time limit on a busy host is asked again", %{tmp_dir: dir} do
    assert {_out, 0, 2} = start(dir, [124, 0])
  end

  test "a browser that exits with an error fails at its first start", %{tmp_dir: dir} do
    {out, status, starts} = start(dir, [127, 0])
    assert {status != 0, starts} == {true, 1}, out
    assert out =~ "does not start as dev1 (exit 127)", out
  end
end
