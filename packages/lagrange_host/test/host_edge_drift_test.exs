defmodule LagrangeHost.HostEdgeDriftTest do
  @moduledoc "`deployment/FR-237/S2`, `deployment/FR-237/S3`: the host's drift compares Caddy's live configuration, less each runtime namespace, with `caddy adapt` of `/etc/caddy`."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @adapted Path.expand("fixtures/edge_drift/adapted.json", __DIR__)
  @hosting Path.expand("../../lagrange_hosting/priv/ansible/roles", __DIR__)

  defp adapted, do: @adapted |> File.read!() |> JSON.decode!()

  defp routes(config, path, fun), do: update_in(config, path, fun)

  defp srv0(config, fun),
    do: routes(config, ["apps", "http", "servers", "srv0", "routes"], fun)

  defp errors(config, fun),
    do: routes(config, ["apps", "http", "servers", "srv0", "errors", "routes"], fun)

  defp route(id, host) do
    %{
      "@id" => id,
      "match" => [%{"host" => [host]}],
      "handle" => [%{"handler" => "reverse_proxy", "upstreams" => [%{"dial" => "10.0.0.1:4000"}]}],
      "terminal" => true
    }
  end

  defp drift(root, live, want \\ nil) do
    bin = Path.join(root, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(root, "live.json"), JSON.encode!(live))
    File.write!(Path.join(root, "caddy.env"), "LAGRANGE_ASK_ENDPOINT=http://127.0.0.1:4009/ask\n")

    for {tool, file} <- [{"curl", "live.json"}, {"caddy", "adapted.json"}] do
      File.write!(Path.join(bin, tool), "#!/bin/sh\ncat \"#{Path.join(root, file)}\"\n")
      File.chmod!(Path.join(bin, tool), 0o755)
    end

    if want,
      do: File.write!(Path.join(root, "adapted.json"), JSON.encode!(want)),
      else: File.cp!(@adapted, Path.join(root, "adapted.json"))

    {:ok, parts} = LagrangeHost.Edge.parts([@hosting])

    {:ok, rows} =
      LagrangeHost.Allocation.rows([
        %{"name" => "demo", "index" => 0, "extensions" => ["lagrange_hosting"]},
        %{"name" => "shop", "index" => 1}
      ])

    vars = %{
      "lagrange_product" => "demo",
      "lagrange_host_allocation" => rows,
      "lagrange_edge_parts" => LagrangeHost.Edge.runtime(parts),
      "lagrange_edge_state" => %{"results" => [%{"status" => %{"ActiveState" => "active"}}]},
      "lagrange_caddy_env" => Path.join(root, "caddy.env"),
      "lagrange_caddy_file" => "/etc/caddy/Caddyfile"
    }

    tasks = [
      %{
        "ansible.builtin.import_role" => %{
          "name" => "platform",
          "tasks_from" => "caddy_drift.yml"
        }
      }
    ]

    File.write!(
      Path.join(root, "play.yml"),
      JSON.encode!([%{hosts: "localhost", gather_facts: false, vars: vars, tasks: tasks}])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
        ["-c", "local", "play.yml", "--check"],
      cd: root,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"LAGRANGE_PRODUCT", nil},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  describe "deployment/FR-237/S2" do
    @describetag scenario: "deployment/FR-237/S2"

    @tag subject: "deployment/FR-237/S2"
    test "demo's runtime routes and error route leave no edge difference", %{tmp_dir: root} do
      live =
        adapted()
        |> srv0(
          &[
            route("demo-route-a-example", "a.example"),
            route("demo-route-b-example", "b.example") | &1
          ]
        )
        |> errors(&[route("demo-upstream-failed", "a.example") | &1])

      {out, status} = drift(root, live)
      assert status == 0, out

      assert out =~
               "Read-back, the live edge differs from /etc/caddy only inside the runtime namespaces"

      refute out =~ "skipping: [localhost]"
    end

    @tag subject: "deployment/FR-237/S2"
    test "an error block that holds only demo's routes leaves no edge difference",
         %{tmp_dir: root} do
      want = update_in(adapted(), ["apps", "http", "servers", "srv0"], &Map.delete(&1, "errors"))

      live =
        put_in(want, ["apps", "http", "servers", "srv0", "errors"], %{
          "routes" => [route("demo-upstream-failed", "a.example")]
        })

      {out, status} = drift(root, live, want)
      assert status == 0, out
    end
  end

  describe "deployment/FR-237/S3" do
    @describetag scenario: "deployment/FR-237/S3"

    @tag subject: "deployment/FR-237/S3"
    test "a route outside demo- is reported at its path", %{tmp_dir: root} do
      live =
        adapted()
        |> srv0(
          &[route("demo-route-a-example", "a.example"), route("shop-route-x", "x.example") | &1]
        )

      {out, status} = drift(root, live)
      assert status != 0, out

      assert out =~
               "Caddy's live configuration differs from caddy adapt of /etc/caddy/Caddyfile at " <>
                 "/apps/http/servers/srv0/routes/0/@id, outside the runtime namespaces demo-"
    end

    @tag subject: "deployment/FR-237/S3"
    test "a changed rendered route is reported at its path", %{tmp_dir: root} do
      live =
        srv0(adapted(), fn [shop | rest] ->
          [
            put_in(
              shop,
              ["handle", Access.at(0), "upstreams", Access.at(0), "dial"],
              "127.0.0.1:9999"
            )
            | rest
          ]
        end)

      {out, status} = drift(root, live)
      assert status != 0, out
      assert out =~ "at /apps/http/servers/srv0/routes/0/handle/0/upstreams/0/dial,"
    end
  end
end
