# protects: deployment/FR-432 the loop host keeps one Hex cache, fills it on a
# timer and after a tracked lock moves, sets it as each loop account's
# HEX_HOME, and a deps.get that fails online is retried once offline from it.
# guards: loop_host files/lagrange-hex-deps-get templates/lagrange-hex-cache.service.j2
defmodule LagrangeHost.LoopHostHexCacheTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [write_bins: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @loop_host Path.join(LagrangeHost.package_roles(), "loop_host")
  @wrapper Path.join(@loop_host, "files/lagrange-hex-deps-get")
  @render Path.join(LagrangeHost.priv(), "bin/render.sh")

  # Hex as far as the wrapper sees it: online, the API address is
  # unreachable; offline, each package of the lock comes from the cache.
  @bins %{
    "mix" => ~S"""
    #!/bin/sh
    echo "mix $* offline=${HEX_OFFLINE:-} timeout=${HEX_HTTP_TIMEOUT:-} home=$HEX_HOME" >> "$STUB_LOG"
    if [ "${HEX_OFFLINE:-}" != 1 ]; then
      [ -e "$STUB_ONLINE" ] && { echo "All dependencies are up to date"; exit 0; }
      echo "** (Mix) Failed to fetch record for hexpm/idna from registry (using cache instead): $HEX_API_URL econnrefused" >&2
      exit 1
    fi
    while read -r name version; do
      [ -f "$HEX_HOME/packages/hexpm/$name-$version.tar" ] ||
        { echo "** (Mix) No package with name $name (version $version) in the offline cache" >&2; exit 1; }
    done < "$STUB_LOCK"
    echo "All dependencies are up to date"
    """
  }

  defp fetch(dir, packages, opts \\ []) do
    bin = write_bins(dir, @bins)
    home = Path.join(dir, "hex")
    File.mkdir_p!(Path.join(home, "packages/hexpm"))

    for p <- Keyword.get(opts, :cached, packages),
        do: File.touch!(Path.join(home, "packages/hexpm/#{p}.tar"))

    lock = Path.join(dir, "lock")
    File.write!(lock, Enum.map_join(packages, "", &(String.replace(&1, "-", " ") <> "\n")))
    online = Path.join(dir, "online")
    if opts[:online], do: File.touch!(online)

    System.cmd(@wrapper, [],
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"HEX_HOME", home},
        {"HEX_API_URL", "http://127.0.0.1:9"},
        {"HEX_OFFLINE", nil},
        {"HEX_HTTP_TIMEOUT", nil},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_LOCK", lock},
        {"STUB_ONLINE", online},
        {"LAGRANGE_HEX_EVENTS", Path.join(dir, "events.jsonl")}
      ]
    )
  end

  defp events(dir) do
    case File.read(Path.join(dir, "events.jsonl")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      {:error, _} -> []
    end
  end

  defp runs(dir), do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  describe "deployment/FR-432/S1" do
    @tag scenario: "deployment/FR-432/S1"
    test "hex.pm does not answer: the fetch succeeds from the cache and records one fallback", %{
      tmp_dir: dir
    } do
      assert {out, 0} = fetch(dir, ~w(idna-6.1.1 unicode_util_compat-0.7.0))
      assert out =~ "offline"

      assert [online, offline] = runs(dir)
      assert online =~ "mix deps.get offline= timeout=30"
      assert offline =~ "mix deps.get offline=1"
      assert [%{"event" => "deps_offline_fallback", "dir" => ^dir}] = events(dir)
    end

    test "a package missing from the cache still fails, naming it", %{tmp_dir: dir} do
      assert {out, status} = fetch(dir, ~w(idna-6.1.1 ash-3.37.3), cached: ~w(idna-6.1.1))
      assert status != 0
      assert out =~ "ash"
      assert length(runs(dir)) == 2
    end

    test "an answering hex.pm fetches once and records nothing", %{tmp_dir: dir} do
      assert {_out, 0} = fetch(dir, ~w(idna-6.1.1), online: true)
      assert [_one] = runs(dir)
      assert events(dir) == []
    end

    test "the lane gate and the repository setup fetch through the wrapper" do
      assert File.read!(Path.join(@loop_host, "files/lagrange-lane-gate")) =~
               "lagrange-hex-deps-get"

      assert File.read!(Path.join(@loop_host, "tasks/repo.yml")) =~ "lagrange_hex_deps_get"
    end
  end

  defp render(dir, template, vars) do
    dest = Path.join(dir, Path.rootname(template, ".j2"))

    {out, status} =
      System.cmd(
        @render,
        [
          Path.join(@loop_host, "templates/" <> template),
          dest,
          "@" <> Path.join(@loop_host, "defaults/main.yml"),
          JSON.encode!(vars)
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  @vars %{
    "lagrange_loop_owner" => %{"name" => "dev1"},
    "lagrange_hex_cache_owner_home" => "/home/dev1",
    "lagrange_loop_repos" => [
      %{"name" => "lagrange"},
      %{"name" => "resher", "path" => "~/work/resher"}
    ]
  }

  describe "deployment/FR-432/S2" do
    @tag scenario: "deployment/FR-432/S2"
    test "the role renders the cache directory, the timer, the service of both locks and HEX_HOME",
         %{
           tmp_dir: dir
         } do
      locks = ["/home/dev1/loops/lagrange/mix.lock", "/home/dev1/work/resher/mix.lock"]

      tmpfiles = render(dir, "lagrange-hex-cache.tmpfiles.j2", @vars)
      assert tmpfiles =~ ~r{^d /var/cache/lagrange/hex 2775 dev1 loopers -$}m

      timer = render(dir, "lagrange-hex-cache.timer.j2", @vars)
      assert timer =~ ~r/^OnCalendar=\*-\*-\* 00\/6:00:00$/m
      assert timer =~ "Persistent=true"

      service = render(dir, "lagrange-hex-cache.service.j2", @vars)
      assert service =~ ~r/^User=dev1$/m
      assert service =~ ~r/^Environment=HEX_HOME=\/var\/cache\/lagrange\/hex$/m
      assert service =~ "lagrange-hex-cache " <> Enum.join(locks, " ")

      path = render(dir, "lagrange-hex-cache.path.j2", @vars)
      for lock <- locks, do: assert(path =~ ~r/^PathChanged=#{Regex.escape(lock)}$/m)
      assert path =~ ~r/^Unit=lagrange-hex-cache.service$/m

      env = render(dir, "lagrange-hex.env.conf.j2", @vars)
      assert env =~ ~r/^HEX_HOME=\/var\/cache\/lagrange\/hex$/m
    end

    test "a schedule and a directory from the inventory replace the defaults", %{tmp_dir: dir} do
      vars =
        Map.merge(@vars, %{
          "lagrange_hex_cache_schedule" => "hourly",
          "lagrange_hex_cache_dir" => "/srv/hex"
        })

      assert render(dir, "lagrange-hex-cache.timer.j2", vars) =~ ~r/^OnCalendar=hourly$/m
      assert render(dir, "lagrange-hex.env.conf.j2", vars) =~ ~r/^HEX_HOME=\/srv\/hex$/m
    end
  end
end
