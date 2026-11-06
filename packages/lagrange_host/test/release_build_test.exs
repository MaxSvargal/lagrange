defmodule LagrangeHost.ReleaseBuildTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @bin Path.expand("../priv/bin", __DIR__)
  @sha String.duplicate("c", 40)

  defp put(path, body, mode \\ 0o644) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    File.chmod!(path, mode)
  end

  defp build(dir, opts \\ []) do
    ops = Keyword.get(opts, :ops, ~w(ops/ansible ops/host ops/caddy))
    packages = Path.join(dir, "packages")
    File.mkdir_p!(Path.join(packages, "lagrange_host/priv"))
    File.cp_r!(@bin, Path.join(packages, "lagrange_host/priv/bin"))
    put(Path.join(packages, "lagrange_host/priv/ansible/roles/platform/tasks/main.yml"), "---\n")

    put(
      Path.join(packages, "lagrange_browser/priv/ansible/roles/browser/tasks/main.yml"),
      "---\n"
    )

    put(Path.join(packages, "lagrange_kernel/priv/repo/seeds.exs"), "")
    put(Path.join(dir, "services.env"), "LAGRANGE_POSTGRES=18\n")

    product = Path.join(dir, "product")
    for sub <- ops, do: File.mkdir_p!(Path.join(product, sub))
    put(Path.join(product, "mix.exs"), "")
    put(Path.join(product, "mise.toml"), "")
    put(Path.join(product, "services.env"), "LAGRANGE_SHOP=1\n")
    put(Path.join(dir, "none.env"), "")
    ebin = if opts[:ex_sandbox], do: ex_sandbox(dir, product), else: ""

    stubs = Path.join(dir, "stubs")
    put(Path.join(stubs, "git"), "#!/bin/sh\necho #{@sha}\n", 0o755)

    put(
      Path.join(stubs, "mix"),
      """
      #!/bin/sh
      [ "$1" = release ] || { [ "$1" = help ] && exit 1; exit 0; }
      mkdir -p "$5/bin" "$5/erts-0/bin" "$5/lib/ex_sandbox-1.10.0"
      printf '#!/bin/sh\\n' >"$5/erts-0/bin/erlexec"
      chmod +x "$5/erts-0/bin/erlexec"
      [ -z "#{ebin}" ] || cp -R "#{ebin}" "$5/lib/ex_sandbox-1.10.0/ebin"
      printf '#!/bin/sh\\n' >"$5/bin/$2"
      chmod +x "$5/bin/$2"
      printf %s "$LAGRANGE_RELEASE_COMMIT" >"$5/COMMIT"
      """,
      0o755
    )

    {out, status} =
      System.cmd(
        "bash",
        [Path.join(packages, "lagrange_host/priv/bin/release.sh"), "build", @sha],
        cd: product,
        stderr_to_stdout: true,
        env: [
          {"PATH", stubs <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_ROOT", Path.join(dir, "opt")},
          {"LAGRANGE_RELEASE", "demo"},
          {"LAGRANGE_PRODUCT_ENV", Path.join(dir, "none.env")},
          {"LAGRANGE_CGROUP_ROOT", Path.join(dir, "cgroup")},
          {"LAGRANGE_GATEWAY_ROOT", Path.join(dir, "gateway")}
        ]
      )

    assert status == 0, out
    Path.join([dir, "opt/releases", @sha])
  end

  defp ex_sandbox(dir, product) do
    put(Path.join(product, "deps/ex_sandbox/mix.exs"), ~s(  @version "1.10.0"\n))

    put(
      Path.join(product, "mix.lock"),
      ~s(  "ex_sandbox": {:git, "/srv/git/ex_sandbox.git", "56441aff58cf900dbacc8b3cf135bab902f28c37", []},\n)
    )

    File.mkdir_p!(Path.join(dir, "gateway"))
    src = Path.join(dir, "protocol.ex")
    ebin = Path.join(dir, "ebin")
    File.mkdir_p!(ebin)

    File.write!(src, """
    defmodule ExSandbox.Gateway.Protocol do
      def client_version, do: 3
      def versions, do: [3, 2]
    end
    """)

    {_, 0} = System.cmd("elixirc", ["-o", ebin, src], stderr_to_stdout: true)
    ebin
  end

  describe "deployment/FR-222: the build records the wire versions" do
    test "the release records its client's version and the gateway the versions it speaks",
         %{tmp_dir: dir} do
      release = build(dir, ex_sandbox: true)

      assert File.read!(Path.join(release, "GATEWAY_WIRE")) == "3\n"

      assert File.read!(Path.join(dir, "gateway/1.10.0-56441aff58cf/GATEWAY_WIRE")) ==
               "3 2\n"
    end

    test "a release without ex_sandbox records nothing", %{tmp_dir: dir} do
      refute File.exists?(Path.join(build(dir), "GATEWAY_WIRE"))
    end
  end

  @tag scenario: "deployment/FR-083/S4"
  test "the release carries every package that ships Ansible roles", %{tmp_dir: dir} do
    shipped = Path.join(build(dir), "packages")

    assert File.ls!(shipped) |> Enum.sort() == ["lagrange_browser", "lagrange_host"]

    assert File.regular?(
             Path.join(shipped, "lagrange_browser/priv/ansible/roles/browser/tasks/main.yml")
           )

    assert File.regular?(Path.join(shipped, "lagrange_host/priv/bin/release.sh"))
  end

  @tag scenario: "deployment/FR-083/S4"
  test "the release carries the framework's and the product's services.env where its playbook reads them",
       %{tmp_dir: dir} do
    release = build(dir)

    assert File.read!(Path.join(release, "deps/lagrange/services.env")) ==
             "LAGRANGE_POSTGRES=18\n"

    assert File.read!(Path.join(release, "services.env")) == "LAGRANGE_SHOP=1\n"
  end

  @tag scenario: "deployment/FR-203/S3"
  test "a guest with no site of its own builds a release without one", %{tmp_dir: dir} do
    release = build(dir, ops: ~w(ops/ansible ops/host))

    assert File.dir?(Path.join(release, "ops/host"))
    refute File.exists?(Path.join(release, "ops/caddy"))
  end
end
