defmodule LagrangeHost.LoopServeEnvTest do
  @moduledoc "`deployment/FR-345`: a plain env value a loop row's `serve:` adds reaches its running staging."
  use ExUnit.Case, async: true

  @serve %{
    "domain" => "shop.example.test",
    "port" => 4950,
    "release" => "shop",
    "migrate" => "Shop.Release.migrate()"
  }

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @loop_host Path.join(LagrangeHost.package_roles(), "loop_host")

  defp task(name) do
    Path.join(@loop_host, "tasks/serve_row.yml")
    |> YamlElixir.read_from_file!()
    |> Enum.find(&(&1["name"] =~ name))
  end

  defp render(template, dir, vars) do
    dest = Path.join(dir, Path.basename(template, ".j2"))

    facts =
      for name <- ["serve name", "names and paths"],
          reduce: %{},
          do: (acc -> Map.merge(acc, task(name)["ansible.builtin.set_fact"]))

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

  defp env_file(dir, serve) do
    render(Path.join(@loop_host, "templates/serve.env.j2"), dir, %{
      "lagrange_loop_group" => "shop",
      "lagrange_loop_owner" => %{"name" => "dev1"},
      "lagrange_loop_repos" => [%{"name" => "shop", "branch" => "main", "serve" => serve}],
      "lagrange_serve_row" => %{"name" => "shop", "serve" => serve},
      "lagrange_serve_values" => %{"db_app" => "0a1b"}
    })
  end

  @tag scenario: "deployment/FR-345/S2"
  @tag subject: "deployment/FR-345/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a plain env value the row adds lands in the env file and restarts the running release",
       %{tmp_dir: dir} do
    toggled = Map.put(@serve, "env", %{"SHOP_DEMO_SEED" => "enabled"})

    assert {:ok, _rows} =
             LagrangeHost.LoopRows.check(
               %{"name" => "dev1"},
               nil,
               [%{"name" => "shop", "branch" => "main", "serve" => toggled}],
               [%{"name" => "dev1"}],
               "loop.yml"
             )

    refute env_file(dir, @serve) =~ "SHOP_DEMO_SEED"
    assert env_file(dir, toggled) =~ ~r/^SHOP_DEMO_SEED="enabled"$/m

    runs = task("installed release runs")
    assert runs["when"] == "lagrange_serve_current.stat.exists"
    state_src = Path.join(dir, "state.j2")
    File.write!(state_src, runs["ansible.builtin.systemd_service"]["state"])

    for {env_changed, state} <- [{true, "restarted"}, {false, "started"}] do
      assert render(state_src, dir, %{
               "lagrange_serve_env_written" => %{"changed" => env_changed},
               "lagrange_serve_unit_written" => %{"changed" => false}
             }) == state
    end
  end
end
