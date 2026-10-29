defmodule LagrangeHost.ReleaseBuildTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @bin Path.expand("../priv/bin", __DIR__)
  @sha String.duplicate("c", 40)

  defp put(path, body, mode \\ 0o644) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    File.chmod!(path, mode)
  end

  @tag scenario: "deployment/FR-083/S4"
  test "the release carries every package that ships Ansible roles", %{tmp_dir: dir} do
    packages = Path.join(dir, "packages")
    File.mkdir_p!(Path.join(packages, "lagrange_host/priv"))
    File.cp_r!(@bin, Path.join(packages, "lagrange_host/priv/bin"))
    put(Path.join(packages, "lagrange_host/priv/ansible/roles/platform/tasks/main.yml"), "---\n")

    put(
      Path.join(packages, "lagrange_browser/priv/ansible/roles/browser/tasks/main.yml"),
      "---\n"
    )

    put(Path.join(packages, "lagrange_kernel/priv/repo/seeds.exs"), "")

    product = Path.join(dir, "product")
    for sub <- ~w(ops/ansible ops/host ops/caddy), do: File.mkdir_p!(Path.join(product, sub))
    put(Path.join(product, "mix.exs"), "")
    put(Path.join(product, "mise.toml"), "")
    put(Path.join(dir, "none.env"), "")

    stubs = Path.join(dir, "stubs")
    put(Path.join(stubs, "git"), "#!/bin/sh\necho #{@sha}\n", 0o755)

    put(
      Path.join(stubs, "mix"),
      """
      #!/bin/sh
      [ "$1" = release ] || { [ "$1" = help ] && exit 1; exit 0; }
      mkdir -p "$5/bin"
      printf '#!/bin/sh\\n' >"$5/bin/$2"
      chmod +x "$5/bin/$2"
      printf %s "$LAGRANGE_RELEASE_COMMIT" >"$5/COMMIT"
      """,
      0o755
    )

    {_, 0} =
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

    shipped = Path.join([dir, "opt/releases", @sha, "packages"])

    assert File.ls!(shipped) |> Enum.sort() == ["lagrange_browser", "lagrange_host"]

    assert File.regular?(
             Path.join(shipped, "lagrange_browser/priv/ansible/roles/browser/tasks/main.yml")
           )

    assert File.regular?(Path.join(shipped, "lagrange_host/priv/bin/release.sh"))
  end
end
