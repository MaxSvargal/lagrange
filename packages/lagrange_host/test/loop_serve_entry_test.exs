defmodule LagrangeHost.LoopServeEntryTest do
  @moduledoc "`deployment/FR-404`: an entry link lets a browser into a served row without a basic-auth prompt."
  use ExUnit.Case, async: true

  @serve %{
    "domain" => "shop.example.test",
    "port" => 4950,
    "release" => "shop",
    "migrate" => "Shop.Release.migrate()"
  }

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @loop_host Path.join(LagrangeHost.package_roles(), "loop_host")

  defp tasks(file), do: YamlElixir.read_from_file!(Path.join(@loop_host, "tasks/#{file}"))
  defp task(file, name), do: Enum.find(tasks(file), &(&1["name"] =~ name))

  defp render(template, dir, vars) do
    dest = Path.join(dir, Path.basename(template, ".j2"))
    facts = task("serve_row.yml", "names and paths")["ansible.builtin.set_fact"]

    {out, status} =
      System.cmd(
        @render,
        [template, dest, "@" <> Path.join(@loop_host, "defaults/main.yml")] ++
          [JSON.encode!(Map.merge(facts, vars))],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  describe "deployment/FR-404/S4" do
    @describetag scenario: "deployment/FR-404/S4"
    @describetag subject: "deployment/FR-404/S4"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "the token and cookie are made once and follow the password", %{tmp_dir: dir} do
      made = task("serve_row.yml", "generated once")
      assert made["no_log"] == true

      script_src = Path.join(dir, "make.sh.j2")
      File.write!(script_src, made["ansible.builtin.shell"]["cmd"])
      secrets = Path.join(dir, "secrets")
      File.mkdir_p!(secrets)

      script =
        render(script_src, dir, %{"lagrange_serve" => @serve, "lagrange_serve_secrets" => secrets})

      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)

      # Like caddy hash-password, and a hash that follows its input, so a new password reads as a new hash.
      File.write!(
        Path.join(bin, "caddy"),
        "#!/bin/sh\nIFS= read -r p || exit 1\n[ ${#p} -le 72 ] || exit 1\necho \"hash-$p\"\n"
      )

      File.chmod!(Path.join(bin, "caddy"), 0o755)
      path = bin <> ":" <> System.get_env("PATH")

      run = fn ->
        {out, status} =
          System.cmd("bash", ["-c", script], env: [{"PATH", path}], stderr_to_stdout: true)

        assert status == 0, out
        String.split(out, "\n", trim: true)
      end

      read = fn ->
        Map.new(~w(basic_auth basic_auth.hash enter_link enter_cookie), fn name ->
          {name, File.read!(Path.join(secrets, name))}
        end)
      end

      assert run.() == ~w(db_owner db_app basic_auth basic_auth.hash enter_link enter_cookie)
      first = read.()

      assert first["enter_link"] =~ ~r/\A[0-9a-f]{64}\z/
      assert first["enter_cookie"] =~ ~r/\A[0-9a-f]{64}\z/
      assert first["enter_link"] != first["enter_cookie"]

      refute first["enter_link"] == first["basic_auth"] or
               first["enter_cookie"] == first["basic_auth"]

      assert run.() == []
      assert read.() == first

      # The password is rotated later than it was made, as on a host: the hash rule reads mtimes.
      for name <- File.ls!(secrets),
          do: File.touch!(Path.join(secrets, name), {{2026, 1, 1}, {0, 0, 0}})

      File.rm!(Path.join(secrets, "basic_auth"))
      assert run.() == ~w(basic_auth basic_auth.hash enter_link enter_cookie)
      second = read.()

      for name <- Map.keys(first), do: assert(second[name] != first[name], name)
      assert second["enter_link"] =~ ~r/\A[0-9a-f]{64}\z/
      assert second["enter_cookie"] =~ ~r/\A[0-9a-f]{64}\z/
      assert second["enter_link"] != second["enter_cookie"]
    end

    test "the token and cookie reach the site through the row's values, unlogged" do
      read = task("serve_row.yml", "secrets, read")
      assert read["no_log"] == true
      assert read["loop"] =~ "'enter_link'"
      assert read["loop"] =~ "'enter_cookie'"
      assert task("serve_row.yml", "secret values")["no_log"] == true
    end
  end
end
