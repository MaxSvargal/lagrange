defmodule Gatehouse.SourceRules.ShellTest do
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @config """
  [
    shell: [
      operator: ["ops/*.sh", "ops/host/**/*.sh"],
      scripts: ["docker/*.sh"],
      accounts: [
        "ops/{host,deploy}/**/*.sh",
        "packages/lagrange_host/priv/bin/*.sh",
        "ops/ansible/roles/*/tasks/**/*.yml"
      ],
      account_names: ["acme", "acme-ci", "acme-deploy", "acme-gw"]
    ]
  ]
  """

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(dir, name),
    do:
      [Gatehouse.SourceRules.Shell] |> SourceRules.findings(dir, name, []) |> Enum.map(& &1.file)

  describe "deployment/FR-075/S2: a restated account name is refused" do
    @tag subject: ["Gatehouse.SourceRules.Shell/account-name-literal", "deployment/FR-075/S2"]
    test "an assigned account name is named, a map read and a logger tag are not", %{tmp_dir: dir} do
      put(dir, ".gatehouse.exs", @config)
      put(dir, "ops/host/a.sh", "BUILD_USER=acme-ci\n")
      put(dir, "ops/host/b.sh", "PROBE_ACCOUNT=\"${PROBE_ACCOUNT:-acme}\"\n")

      put(
        dir,
        "ops/host/c.sh",
        "BUILD_USER=\"$ACME_BUILD_USER\"\nlogger -t acme-deploy x\nACCOUNTS_ENV=/etc/acme/accounts.env\n"
      )

      put(dir, "ops/deploy/release.sh", "export DEPLOY_USER=acme-deploy\n")

      put(
        dir,
        "ops/ansible/roles/r/tasks/main.yml",
        "    owner: acme-gw\n    group: \"{{ x }}\"\n"
      )

      put(dir, "ops/other/d.sh", "BUILD_USER=acme-ci\n")

      assert findings(dir, "account_name_literal") == [
               "ops/ansible/roles/r/tasks/main.yml",
               "ops/deploy/release.sh",
               "ops/host/a.sh",
               "ops/host/b.sh"
             ]
    end

    test "a project that names no accounts refuses no literal", %{tmp_dir: dir} do
      put(
        dir,
        ".gatehouse.exs",
        String.replace(
          @config,
          ~s(account_names: ["acme", "acme-ci", "acme-deploy", "acme-gw"]),
          "account_names: []"
        )
      )

      put(dir, "ops/host/a.sh", "BUILD_USER=acme-ci\n")

      assert findings(dir, "account_name_literal") == []
    end
  end

  describe "deployment/FR-076/S2: a raw account switch is refused" do
    @tag subject: ["Gatehouse.SourceRules.Shell/raw-account-switch", "deployment/FR-076/S2"]
    test "setpriv by name, sudo -u and runuser -u are named; numeric ids and distribution accounts are not",
         %{tmp_dir: dir} do
      put(dir, ".gatehouse.exs", @config)
      put(dir, "ops/host/a.sh", "setpriv --reuid=\"$BUILD_USER\" --regid=x cmd\n")
      put(dir, "ops/host/b.sh", "sudo -n -u build -H git status\n")
      put(dir, "ops/deploy/release.sh", "runuser -u acme -- cmd\n")
      put(dir, "packages/lagrange_host/priv/bin/c.sh", "runuser -u alerts -- cmd\n")
      put(dir, "ops/ansible/roles/r/tasks/main.yml", "  command: runuser -u {{ acct }} -- id\n")

      put(
        dir,
        "ops/host/ok1.sh",
        "setpriv --reuid=1000 --regid=1000 id\nREQUIRED=\"nft setpriv\"\n"
      )

      put(dir, "ops/host/ok2.sh", "runuser -u postgres -- psql\nsudo -n install -d x\n")

      put(
        dir,
        "ops/host/ok3.sh",
        "# setpriv --reuid=acme\n/usr/local/bin/acme-as -n acme cmd\n"
      )

      assert findings(dir, "raw_account_switch") == [
               "ops/ansible/roles/r/tasks/main.yml",
               "ops/deploy/release.sh",
               "ops/host/a.sh",
               "ops/host/b.sh",
               "packages/lagrange_host/priv/bin/c.sh"
             ]
    end
  end

  describe "deployment/FR-084/S1: a product's scripts are covered by its own globs" do
    @tag subject: "Gatehouse.SourceRules.Shell/early-grep-under-pipefail"
    test "an early-exit grep is named under pipefail only, and its fix is not", %{tmp_dir: dir} do
      put(dir, ".gatehouse.exs", @config)
      put(dir, "ops/a.sh", "set -euo pipefail\nlist | grep -qx caddy && echo ok\n")
      put(dir, "ops/b.sh", "set -eu\nlist | grep -q caddy\n")

      put(
        dir,
        "ops/c.sh",
        "set -o pipefail\nlist | grep -x dnsmasq >/dev/null\n# list | grep -q x\n"
      )

      put(dir, "docker/d.sh", "set -uo pipefail\nlist | tr a b | grep -Fm1 x\n")

      assert findings(dir, "pipefail_early_grep") == ["docker/d.sh", "ops/a.sh"]
    end

    @tag subject: "Gatehouse.SourceRules.Shell/stat-gnu-probed-first"
    test "stat -f with a format is named unless stat -c is probed first", %{tmp_dir: dir} do
      put(dir, ".gatehouse.exs", @config)
      put(dir, "ops/bsd.sh", "mode=$(stat -f '%Lp' f 2>/dev/null || stat -c '%a' f)\n")
      put(dir, "ops/gnu.sh", "mode=$(stat -c '%a' f 2>/dev/null || stat -f '%Lp' f)\n")
      put(dir, "docker/fs.sh", "stat -f -c %T /sys/fs/cgroup\n")

      assert findings(dir, "stat_gnu_first") == ["ops/bsd.sh"]
    end

    @tag subject: ["Gatehouse.SourceRules.Shell/bash3-operator-scripts", "deployment/FR-084/S1"]
    test "bash 4 constructs are named in operator scripts only", %{tmp_dir: dir} do
      put(dir, ".gatehouse.exs", @config)
      put(dir, "ops/host/a.sh", "declare -A PORT=([p]=1)\n")
      put(dir, "ops/host/b.sh", "mapfile -t rows < <(true)\n")
      put(dir, "ops/host/c.sh", "echo \"${name,,}\"\n")
      put(dir, "ops/host/d.sh", "# mapfile is bash 4\nname=x\n")
      put(dir, "docker/e.sh", "declare -A PORT=([p]=1)\n")

      assert findings(dir, "bash3_operator_scripts") == [
               "ops/host/a.sh",
               "ops/host/b.sh",
               "ops/host/c.sh"
             ]
    end

    @tag subject: "Gatehouse.SourceRules.Shell/outside-script"
    test "a script outside the configured globs is not checked", %{tmp_dir: dir} do
      put(dir, ".gatehouse.exs", @config)
      put(dir, "tools/a.sh", "declare -A PORT=([p]=1)\n")
      put(dir, "ops/other/b.sh", "mapfile -t rows < <(true)\n")

      assert findings(dir, "bash3_operator_scripts") == []
    end

    @tag subject: "Gatehouse.SourceRules.Shell/unset"
    test "a project with no shell section is checked nowhere", %{tmp_dir: dir} do
      put(dir, "ops/a.sh", "declare -A PORT=([p]=1)\n")

      assert findings(dir, "bash3_operator_scripts") == []
    end
  end
end
