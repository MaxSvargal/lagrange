# protects: a converge whose pin source lacks the pinned commit stops before any host step with one fail row, and one whose source holds it runs the play (deployment/FR-9342)
defmodule LagrangeHost.HostConvergePinPreflightTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)
  @pin "1111111111111111111111111111111111111111"
  @url "file:///nonexistent/lagrange.git"

  defp root(dir, url) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    config = LagrangeHost.load(root)
    derived = LagrangeHost.Playbook.derive(config, root, [], [LagrangeHost.package_roles()])
    LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), derived)

    File.write!(
      Path.join(root, "mix.lock"),
      ~s|%{\n  "lagrange": {:git, "#{url}", "#{@pin}", [ref: "#{@pin}"]},\n}\n|
    )

    root
  end

  # A fake git: `ls-remote` lists `tips`, a fetch of the pin exits `fetch`, `cat-file` exits
  # `cat`; every call is sent to the test.
  defp git(tips, fetch \\ 128, cat \\ 128) do
    test = self()

    fn "git", args, _opts ->
      send(test, {:git, args})

      cond do
        "ls-remote" in args -> {Enum.map_join(tips, &"#{&1}\trefs/heads/x\n"), 0}
        "fetch" in args -> {"fatal: remote error: upload-pack: not our ref", fetch}
        "cat-file" in args -> {"", cat}
        true -> {"", 0}
      end
    end
  end

  defp converge(root, git, argv \\ []) do
    test = self()

    File.cd!(root, fn ->
      capture_io(fn ->
        try do
          Mix.Tasks.Host.Converge.run(argv,
            runner: fn exe, args, _opts ->
              send(test, {:play, exe, args})
              {"", 0}
            end,
            git: git,
            remote_runner: fn "ssh", _args, _opts -> {"", 0} end,
            dirs: [LagrangeHost.package_roles()],
            lagrange_checkout: root
          )
        rescue
          error in Mix.Error -> IO.puts("RAISED " <> error.message)
        end
      end)
    end)
  end

  @tag scenario: "deployment/FR-9342/S1"
  test "a source without the pinned commit gives one fail row and runs no play", %{
    tmp_dir: dir
  } do
    out = converge(root(dir, @url), git(["2222222222222222222222222222222222222222"]))

    assert [_] = Regex.scan(~r/^fail /m, out), out

    assert out =~
             ~r/^fail pin-source #{Regex.escape(@url)} does not hold the pin #{@pin}; no host step ran/m,
           out

    assert out =~ "RAISED host.converge:", out
    refute_received {:play, _, _}
  end

  @tag scenario: "deployment/FR-9342/S2"
  test "a source with the pinned commit runs the play", %{tmp_dir: dir} do
    out = converge(root(dir, @url), git([@pin]))

    assert out =~ ~r/^ok pin-source #{Regex.escape(@url)} holds the pin #{@pin}$/m, out
    assert out =~ ~r/^ok converge converged$/m, out
    assert_received {:play, "uvx", _}
  end

  @tag scenario: "deployment/FR-9342/S2"
  test "a commit no ref names but the source serves by fetch runs the play", %{tmp_dir: dir} do
    out = converge(root(dir, @url), git([], 0))

    assert out =~ ~r/^ok pin-source .* holds the pin #{@pin}$/m, out
    assert_received {:git, ["--git-dir=" <> _, "fetch", "--quiet", "--depth=1", @url, @pin]}
    assert_received {:play, "uvx", _}
  end

  @tag scenario: "deployment/FR-9342/S1"
  test "a local path source is asked with cat-file", %{tmp_dir: dir} do
    mirror = Path.join(dir, "mirror")
    File.mkdir_p!(mirror)

    out = converge(root(dir, mirror), git([], 0, 1))

    assert out =~ ~r/^fail pin-source .*mirror does not hold the pin/m, out
    assert_received {:git, ["-C", ^mirror, "cat-file", "-e", _]}
    refute_received {:git, ["ls-remote" | _]}
    refute_received {:play, _, _}
  end

  test "a source that does not answer warns and the converge goes on", %{tmp_dir: dir} do
    silent = fn "git", _args, _opts -> {"fatal: unable to access", 128} end

    out = converge(root(dir, @url), silent)

    assert out =~ ~r/^warn pin-source .* did not answer whether it holds the pin/m, out
    assert_received {:play, "uvx", _}
  end
end
