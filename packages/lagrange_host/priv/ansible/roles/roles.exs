%{
  # The release environment lines every product gets (`deployment/FR-279`).
  release_env: "release_env/kernel.env.j2",
  # The sandbox gateway host and its private link to the platform (`deployment/FR-280`).
  gateway: [link: ["wireguard"], roles: ~w(access base firewall)],
  roles: [
    {"accounts", ~w(accounts)},
    {"base", ~w(base)},
    {"toolchain", ~w(buildtools toolchain runtime)},
    {"access", ~w(access)},
    {"firewall", ~w(firewall)},
    {"confinement", ~w(confinement)},
    {"storage", ~w(storage)},
    {"databases", ~w(databases)},
    {"objects", ~w(objects)},
    {"backups", ~w(backups)},
    {"mail", ~w(mail)},
    {"host_backup", ~w(host_backup)},
    {"tenant_backup_target", ~w(tenant_backup_target)},
    {"platform", ~w(platform)},
    {"escrow", ~w(never escrow)},
    {"drift", ~w(drift)},
    {"alerting", ~w(alerting)},
    {"loop_host", ~w(loop_host)},
    # The model egress proxy of a loop host and the exit of its second path (`deployment/FR-2208`).
    {"egress_proxy", ~w(loop_host egress_proxy)},
    {"observe", ~w(observe)}
  ],
  host:
    ~w(accounts base toolchain access firewall confinement databases objects backups mail platform drift observe),
  tenant: ~w(accounts toolchain confinement storage objects backups platform escrow drift alerting),
  products: ~w(accounts storage platform escrow),
  # The apt packages a loop host needs on top of the base role's list (`deployment/FR-405`).
  packages: ~w(tmux inotify-tools dbus-user-session zip python3-yaml),
  loop: [
    "base",
    "toolchain",
    "access",
    "databases",
    {"confinement", "kernel_facilities"},
    {"confinement", "swap"},
    "loop_host",
    "egress_proxy",
    "observe",
    "host_backup",
    "tenant_backup_target"
  ],
  vars: %{
    "lagrange_host_tenant" => "{{ lagrange_host is defined or lagrange_host_owner is defined }}",
    # The host contract (`deployment/FR-210`): bump it in the commit that changes what the other pin reads.
    "lagrange_host_contract" => 2
  }
}
