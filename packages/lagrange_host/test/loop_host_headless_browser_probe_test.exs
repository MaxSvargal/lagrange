# protects: deployment/FR-1610/S1 to S2, the probe starts a row's declared headless browser by its command on the PATH and names a missing library or a denied sandbox; deployment/FR-1609, the row's declaration is checked before any command runs
defmodule LagrangeHost.LoopHostHeadlessBrowserProbeTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import LagrangeHost.HostProbeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @sha String.duplicate("ab", 32)

  defp declare!(root, browser) do
    loop = Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml")

    File.write!(
      loop,
      String.replace(
        File.read!(loop),
        "branch: develop}",
        "branch: develop, headless_browser: #{browser}}"
      )
    )
  end

  defp chrome!(dir, body) do
    path = Path.join(dir, "bin/dev1/chrome")
    File.write!(path, "#!/bin/sh\necho \"dev1 chrome $*\" >> \"$STUB_LOG\"\n#{body}\n")
    File.chmod!(path, 0o755)
  end

  @browser "{source: chrome_for_testing, version: 131.0.6778.85, sha256: #{@sha}}"

  @tag scenario: "deployment/FR-1610/S1"
  test "a declared browser on the PATH that starts is an ok row, started once", %{tmp_dir: dir} do
    root = setup_host(dir, [])
    {out, :ok} = probe(dir, root, [])
    refute out =~ "dev1:headless:", out

    declare!(root, @browser)
    {out, result} = probe(dir, root, [])
    assert out =~ ~r/^fail dev1:headless:chrome chrome is not on the PATH of dev1/m, out
    assert {:error, _} = result

    chrome!(dir, "exit 0")
    {out, :ok} = probe(dir, root, [])
    assert out =~ ~r/^ok dev1:headless:chrome chrome starts headless/m, out

    assert Enum.filter(calls(dir), &String.starts_with?(&1, "dev1 chrome ")) ==
             ["dev1 chrome --headless --dump-dom about:blank"]
  end

  @tag scenario: "deployment/FR-1610/S2"
  test "a browser that lacks a shared library fails naming it, with the converge as the next step",
       %{tmp_dir: dir} do
    root = setup_host(dir, [])
    declare!(root, @browser)

    chrome!(dir, """
    echo "chrome: error while loading shared libraries: libnss3.so: cannot open shared object file: No such file or directory" >&2
    exit 127
    """)

    {out, result} = probe(dir, root, [])

    assert out =~ ~r/^fail dev1:headless:chrome chrome lacks the shared libraries libnss3\.so;/m,
           out

    assert out =~ "next: mix host.converge --host dev"
    assert {:error, _} = result
  end

  test "a sandbox AppArmor denies is named as such", %{tmp_dir: dir} do
    root = setup_host(dir, [])
    declare!(root, @browser)

    chrome!(dir, """
    echo "FATAL:zygote_host_impl_linux.cc(128)] No usable sandbox!" >&2
    exit 133
    """)

    {out, _result} = probe(dir, root, [])

    assert out =~
             ~r/^fail dev1:headless:chrome chrome is denied its sandbox; .*No usable sandbox!/m,
           out
  end

  test "a declaration without its sha256 is refused before any command runs", %{tmp_dir: dir} do
    root = setup_host(dir, [])
    declare!(root, "{source: chrome_for_testing, version: 131.0.6778.85}")

    assert_raise ArgumentError,
                 ~r/row lagrange of lagrange_loop_repos has a headless_browser that is not/,
                 fn -> probe(dir, root, []) end

    assert calls(dir) == []
  end

  test "two versions declared as one command are refused", %{tmp_dir: dir} do
    root = setup_host(dir, [])
    loop = Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml")

    File.write!(
      loop,
      String.replace(
        File.read!(loop),
        "  - {name: lagrange, branch: develop}\n",
        """
          - {name: lagrange, branch: develop, headless_browser: #{@browser}}
          - {name: other, branch: main, headless_browser: {source: chrome_for_testing, version: 132.0.6834.83, sha256: #{@sha}}}
        """
      )
    )

    assert_raise ArgumentError,
                 ~r/rows lagrange and other of lagrange_loop_repos declare different/,
                 fn -> probe(dir, root, []) end
  end
end
