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

    facts =
      for name <- ["serve name", "names and paths"],
          reduce: %{},
          do: (acc -> Map.merge(acc, task("serve_row.yml", name)["ansible.builtin.set_fact"]))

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

  @hash "$2a$14$abcdefghijklmnopqrstuuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ012"
  @token String.duplicate("a1", 32)
  @cookie String.duplicate("c3", 32)

  # The row's site rendered with entry token @token and cookie value @cookie.
  defp site(dir) do
    serve = @serve

    render(Path.join(@loop_host, "templates/serve-site.caddy.j2"), dir, %{
      "lagrange_loop_group" => "shop",
      "lagrange_loop_owner" => %{"name" => "dev1"},
      "lagrange_loop_repos" => [%{"name" => "shop", "branch" => "main", "serve" => serve}],
      "lagrange_serve_row" => %{"name" => "shop", "serve" => serve},
      "lagrange_serve_values" => %{
        "basic_auth.hash" => @hash,
        "enter_link" => @token,
        "enter_cookie" => @cookie
      }
    })
  end

  # The site block's direct lines and its `handle` blocks, in order, as {head, body lines}.
  defp blocks(site) do
    [_header, "shop.example.test {" | rest] = String.split(site, "\n", trim: true)
    {"}", inner} = List.pop_at(rest, -1)

    Enum.chunk_while(
      inner,
      nil,
      fn
        "\thandle" <> _ = line, nil -> {:cont, {String.trim(line), []}}
        "\t}", {head, body} -> {:cont, {head, Enum.reverse(body)}, nil}
        line, {head, body} -> {:cont, {head, [String.trim(line) | body]}}
        line, nil -> {:cont, {:site, [String.trim(line)]}, nil}
      end,
      fn
        nil -> {:cont, nil}
        acc -> {:cont, acc, nil}
      end
    )
  end

  defp matcher(blocks, name) do
    Enum.find_value(blocks, fn
      {:site, ["@" <> rest]} ->
        case String.split(rest, " ", parts: 2) do
          [^name, definition] -> definition
          _other -> nil
        end

      _block ->
        nil
    end)
  end

  defp handle(blocks, head),
    do:
      Enum.find_value(blocks, fn
        {^head, body} -> body
        _ -> nil
      end)

  describe "deployment/FR-404/S1" do
    @describetag scenario: "deployment/FR-404/S1"
    @describetag subject: "deployment/FR-404/S1"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "the entry path sets the host-only cookie and redirects home, with no basic auth",
         %{tmp_dir: dir} do
      blocks = site(dir) |> blocks()

      assert matcher(blocks, "lagrange_enter") == "path /_lagrange/enter/#{@token}"

      assert handle(blocks, "handle @lagrange_enter {") == [
               ~s(header Set-Cookie "__Host-lagrange_enter=#{@cookie}; Path=/; Max-Age=2592000; Secure; HttpOnly; SameSite=Lax"),
               "redir * / 302"
             ]

      assert {:site, ["header X-Robots-Tag noindex"]} = hd(blocks)
    end
  end

  describe "deployment/FR-404/S2" do
    @describetag scenario: "deployment/FR-404/S2"
    @describetag subject: "deployment/FR-404/S2"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "the cookie with the row's value is proxied without basic auth, and no other value is",
         %{tmp_dir: dir} do
      blocks = site(dir) |> blocks()

      assert "header_regexp Cookie " <> pattern = matcher(blocks, "lagrange_entered")
      assert handle(blocks, "handle @lagrange_entered {") == ["reverse_proxy 127.0.0.1:4950"]

      regex = Regex.compile!(pattern)
      cookie = "__Host-lagrange_enter=#{@cookie}"

      for header <- [cookie, "other=1; #{cookie}", "#{cookie}; other=1", "a=b;#{cookie};c=d"],
          do: assert(Regex.match?(regex, header), header)

      for header <- [
            "__Host-lagrange_enter=#{String.duplicate("c3", 31)}",
            "#{cookie}0",
            "x#{cookie}",
            "__Host-lagrange_enter=#{@token}",
            "other=#{@cookie}",
            ""
          ],
          do: refute(Regex.match?(regex, header), header)
    end
  end

  describe "deployment/FR-404/S3" do
    @describetag scenario: "deployment/FR-404/S3"
    @describetag subject: "deployment/FR-404/S3"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "every other request, a wrong token included, falls to basic auth", %{tmp_dir: dir} do
      site = site(dir)
      blocks = blocks(site)

      assert Enum.map(blocks, &elem(&1, 0)) == [
               :site,
               :site,
               "handle @lagrange_enter {",
               :site,
               "handle @lagrange_entered {",
               "handle {"
             ]

      assert handle(blocks, "handle {") == [
               "basic_auth {",
               "shop #{@hash}",
               "}",
               "reverse_proxy 127.0.0.1:4950"
             ]

      assert length(String.split(site, "basic_auth")) == 2
      refute matcher(blocks, "lagrange_enter") =~ "*"
      refute site =~ "/_lagrange/enter/*"
    end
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
