defmodule LagrangeHost.LoopHostWorktreeOwnersTest do
  @moduledoc "`deployment/FR-1522`: `lagrange-worktree-owners` gives a worktree's build and deps back to its owner."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @owners Path.join(@role, "files/lagrange-worktree-owners")

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  describe "the worktree owners helper (deployment/FR-1522)" do
    # `stat -c %u` answers `STUB_UID` for every path, so each file this run made reads as foreign;
    # `chown` logs its arguments and the directory it ran in.
    defp owners_host(dir, uid) do
      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)
      stub(bin, "stat", ~s(echo #{uid}\n))

      stub(bin, "chown", ~S"""
      printf '%s %s\n' "$(pwd)" "$*" >> "$STUB_LOG"
      """)

      root = Path.join(dir, "loops/_loop")
      wt = Path.join(root, "worktrees/lagrange/327036e3")

      for path <- ["_build/test/lib/ecto/ebin/ecto.app", "deps/phoenix/priv/x.js", "lib/a.ex"] do
        File.mkdir_p!(Path.dirname(Path.join(wt, path)))
        File.write!(Path.join(wt, path), "x")
      end

      outside = Path.join(dir, "outside")
      File.mkdir_p!(outside)
      File.write!(Path.join(outside, "secret"), "x")
      File.ln_s!(outside, Path.join(wt, "_build/link"))

      %{bin: bin, root: root, wt: wt, outside: outside, log: Path.join(dir, "log")}
    end

    defp owners(host, args) do
      System.cmd(@owners, args,
        stderr_to_stdout: true,
        env: [{"STUB_LOG", host.log}, {"PATH", host.bin <> ":/usr/bin:/bin"}]
      )
    end

    defp chowned(host) do
      case File.read(host.log) do
        {:ok, text} -> String.split(text, "\n", trim: true)
        _ -> []
      end
    end

    @tag scenario: "deployment/FR-1522/S1"
    test "every foreign path under _build and deps goes to the worktree's owner, nothing else",
         %{tmp_dir: dir} do
      host = owners_host(dir, 4242)
      assert {out, 0} = owners(host, [host.root])
      assert out =~ "changed:"
      assert out =~ host.wt

      lines = chowned(host)
      assert lines != []
      assert Enum.all?(lines, &(&1 =~ " -h 4242 -- "))

      paths =
        for line <- lines,
            [cwd, names] = String.split(line, " -h 4242 -- "),
            name <- String.split(names, " "),
            do: Path.join(cwd, String.trim_leading(name, "./"))

      inside = [Path.join(host.wt, "_build"), Path.join(host.wt, "deps")]
      assert Enum.all?(paths, &String.starts_with?(&1, inside))
      assert Path.join(host.wt, "_build/test/lib/ecto/ebin/ecto.app") in paths
      assert Path.join(host.wt, "deps/phoenix/priv/x.js") in paths
      assert Path.join(host.wt, "_build/link") in paths
      refute Enum.any?(paths, &(&1 =~ "a.ex" or &1 =~ "secret"))
    end

    @tag scenario: "deployment/FR-1522/S1"
    test "a tree its owner already holds is read and nothing changes", %{tmp_dir: dir} do
      {uid, 0} = System.cmd("id", ["-u"])
      host = owners_host(dir, String.trim(uid))
      assert {"", 0} = owners(host, [host.root])
      assert chowned(host) == []
    end

    @tag scenario: "deployment/FR-1522/S2"
    test "a relative or missing root changes nothing", %{tmp_dir: dir} do
      host = owners_host(dir, 4242)
      assert {out, 2} = owners(host, ["loops/_loop"])
      assert out =~ "absolute"
      assert {"", 0} = owners(host, [Path.join(dir, "none")])
      assert chowned(host) == []
    end

    @tag scenario: "deployment/FR-1522/S2"
    test "the role installs the helper and runs it once per loop root of the owner" do
      tasks = YamlElixir.read_from_file!(Path.join(@role, "tasks/worktree_owners.yml"))
      run = Enum.find(tasks, &is_map(&1["ansible.builtin.command"]))
      assert run["loop"] =~ "lagrange_loop_roots"
      assert run["changed_when"] =~ "changed: "

      assert run["ansible.builtin.command"]["argv"] |> Enum.at(0) =~
               "lagrange_loop_worktree_owners"
    end
  end
end
