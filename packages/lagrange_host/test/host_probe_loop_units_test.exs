# protects: the loop probe's items as units (deployment/FR-253/S5, deployment/FR-255/S4, deployment/FR-499/S1 to S2, deployment/FR-566/S1 to S2)
defmodule LagrangeHost.HostProbeLoopUnitsTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import LagrangeHost.HostProbeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  describe "LagrangeHost.LoopProbe.items/4" do
    @tag subject: "LagrangeHost.LoopProbe.items/4/script-as-plain-argument"
    test "the script reaches the account as a plain argument, with no login shell to expand it",
         %{tmp_dir: dir} do
      root = setup_host(dir, [])

      {out, :ok} = probe(dir, root, [])

      refute out =~ "unexpected argv", out
      refute out =~ "no row", out
      assert out =~ ~r/^ok dev1:uv /m, out
    end
  end

  describe "LagrangeHost.LoopProbe.items/4/unit" do
    @describetag subject: "LagrangeHost.LoopProbe.items/4/unit"

    @inactive %{
      {"dev1", "systemctl"} => ~S|[ "$1 $2" = "--user is-active" ] && { echo inactive; exit 3; }|
    }

    test "an active unit is ok and is read under the checkout's unit name", %{tmp_dir: dir} do
      root = setup_host(dir, [])

      {out, :ok} = probe(dir, root, [])

      assert out =~ ~r/^ok dev1:unit:lagrange lagrange-loop-lagrange\.service is active/m, out

      assert Enum.any?(
               calls(dir),
               &(&1 == "dev1 systemctl --user is-active lagrange-loop-lagrange.service")
             )
    end

    test "an inactive unit warns without watch and fails with it", %{tmp_dir: dir} do
      root = setup_host(dir, answers: @inactive)

      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^warn dev1:unit:lagrange .*inactive/m, out

      watch!(root)
      {out, result} = probe(dir, root, [])
      assert out =~ ~r/^fail dev1:unit:lagrange .*inactive.*watch/m, out
      assert {:error, _} = result
    end
  end

  describe "deployment/FR-566" do
    defp second_row!(root, row) do
      loop = Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml")

      File.write!(
        loop,
        String.replace(
          File.read!(loop),
          "branch: develop}\n",
          "branch: develop}\n  - {name: ash_sdui, branch: main, #{row}}\n"
        )
      )
    end

    defp rows_of(out, repo), do: Regex.scan(~r/^\w+ dev1:\w+:#{repo} .*$/m, out)

    @tag scenario: "deployment/FR-566/S1"
    test "a mirror-only row has its mirror row and no other", %{tmp_dir: dir} do
      root = setup_host(dir, [])
      {before, :ok} = probe(dir, root, [])

      second_row!(root, "checkout: false")
      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^ok dev1:mirror:ash_sdui /m, out
      refute out =~ ~r/dev1:(clone|skill|unit):ash_sdui/, out
      assert rows_of(out, "lagrange") == rows_of(before, "lagrange")
      assert result == :ok, out
    end

    @tag scenario: "deployment/FR-566/S2"
    test "a checked-out row is still probed in full", %{tmp_dir: dir} do
      root = setup_host(dir, [])
      second_row!(root, "checkout: true")

      {out, _result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:clone:ash_sdui /m, out
      assert out =~ ~r/^ok dev1:unit:ash_sdui /m, out
      assert out =~ ~r/^ok dev1:clone:lagrange /m, out
    end
  end

  describe "deployment/FR-253/S5" do
    @describetag scenario: "deployment/FR-253/S5"

    defp digest(path),
      do: Base.encode16(:crypto.hash(:sha256, File.read!(path)), case: :lower) <> "  -"

    defp stamp(dir, acct),
      do: Path.join(dir, "homes/#{acct}/.local/state/lagrange/loop_setup.lagrange")

    defp write_state(dir, acct, stamp_body) do
      lock = Path.join(dir, "homes/#{acct}/loops/lagrange/mix.lock")
      profile = Path.join(dir, "homes/#{acct}/.config/lagrange/loop_host.exs")
      File.mkdir_p!(Path.dirname(profile))
      File.write!(lock, "%{}\n")
      File.write!(profile, "[lanes: 1]\n")
      File.write!(stamp(dir, acct), stamp_body.(lock, profile))
    end

    test "a missing stamp and a stamp older than the lock file or profile warn, a current one is ok",
         %{tmp_dir: dir} do
      git = ~S|case "$*" in *rev-parse*) echo c0ffee ;; *) echo 'abc refs/heads/develop' ;; esac|
      root = setup_host(dir, answers: %{{"dev1", "git"} => git})
      File.rm!(stamp(dir, "dev1"))

      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^warn dev1:clone:lagrange .*no successful setup/m, out

      write_state(dir, "dev1", fn _, _ -> "stale\n" end)
      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^warn dev1:clone:lagrange .*changed since its last successful setup/m, out

      write_state(dir, "dev1", fn lock, profile ->
        digest(lock) <> " " <> digest(profile) <> "\n"
      end)

      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^warn dev1:clone:lagrange .*changed since its last successful setup/m, out

      write_state(dir, "dev1", fn lock, profile ->
        digest(lock) <> " " <> digest(profile) <> " c0ffee\n"
      end)

      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^ok dev1:clone:lagrange /m, out
    end
  end

  describe "deployment/FR-255/S4 compact" do
    @describetag scenario: "deployment/FR-255/S4"

    test "single-line JSON in settings and the plugin list resolves the skill", %{tmp_dir: dir} do
      root = setup_host(dir, skill: %{"dev1" => :plugin_compact})

      {out, :ok} = probe(dir, root, [])

      assert out =~ ~r/^ok dev1:skill:lagrange .*installed plugin demo-plugin@demo-market/m, out
    end
  end

  describe "deployment/FR-255/S5" do
    @describetag scenario: "deployment/FR-255/S5"

    test "a checkout with neither, whose pinned platform ships the skill, is ok", %{tmp_dir: dir} do
      {out, :ok} = probe(dir, setup_host(dir, skill: %{"dev1" => :pinned}), [])

      assert out =~
               ~r"^ok dev1:skill:lagrange .*deps/lagrange/packages/gatehouse_openspec, which the loop links"m,
             out
    end
  end

  describe "deployment/FR-255/S4" do
    @describetag scenario: "deployment/FR-255/S4"

    test "the skill from a local copy or an installed enabled plugin is ok, anything else fails",
         %{tmp_dir: dir} do
      root = setup_host(dir, skill: %{"dev1" => :plugin})

      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^ok dev1:skill:lagrange .*installed plugin demo-plugin@demo-market/m, out

      bare = Path.join(dir, "bare")
      File.mkdir_p!(bare)
      root = setup_host(bare, skill: %{"dev1" => :none})
      File.mkdir_p!(Path.join(bare, "homes/dev1/loops/lagrange/.claude"))

      File.write!(
        Path.join(bare, "homes/dev1/loops/lagrange/.claude/settings.json"),
        ~s({\n  "enabledPlugins": {\n    "demo-plugin@demo-market": true\n  }\n}\n)
      )

      {out, result} = probe(bare, root, [])

      assert out =~ ~r/^fail dev1:skill:lagrange .*lagrange-lane-protocol/m, out
      assert out =~ "next: mix host.converge --host dev"
      assert {:error, _} = result
    end
  end

  describe "deployment/FR-499" do
    @shell ".cache/ms-playwright/chromium_headless_shell-1200/chrome-headless-shell-linux64/chrome-headless-shell"

    defp assets!(root) do
      loop = Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml")

      File.write!(
        loop,
        String.replace(File.read!(loop), "branch: develop}", "branch: develop, assets: assets}")
      )
    end

    defp shell!(dir, body) do
      path = Path.join(dir, "homes/dev1/" <> @shell)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "#!/bin/sh\necho \"dev1 shell $*\" >> \"$STUB_LOG\"\n#{body}\n")
      File.chmod!(path, 0o755)
    end

    @tag scenario: "deployment/FR-499/S1"
    test "a row with assets starts the installed browser once, and a host without one is not asked",
         %{tmp_dir: dir} do
      root = setup_host(dir, [])
      {out, :ok} = probe(dir, root, [])
      refute out =~ ~r/dev1:browser /, out

      assets!(root)
      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^warn dev1:browser .*not installed/m, out

      shell!(dir, "exit 0")
      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^ok dev1:browser /m, out

      assert Enum.filter(calls(dir), &String.starts_with?(&1, "dev1 shell ")) ==
               ["dev1 shell --headless --dump-dom about:blank"]
    end

    @tag scenario: "deployment/FR-499/S2"
    test "a browser that lacks a shared library fails naming it, with the converge as the next step",
         %{tmp_dir: dir} do
      root = setup_host(dir, [])
      assets!(root)

      shell!(dir, """
      echo "chrome-headless-shell: error while loading shared libraries: libnspr4.so: cannot open shared object file: No such file or directory" >&2
      exit 127
      """)

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:browser .*lacks the shared libraries libnspr4\.so;/m, out
      assert out =~ "next: mix host.converge --host dev"
      assert {:error, _} = result
    end
  end
end
