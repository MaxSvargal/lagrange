%{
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
    {"platform", ~w(platform)},
    {"escrow", ~w(never escrow)},
    {"drift", ~w(drift)},
    {"alerting", ~w(alerting)},
    {"loop_host", ~w(loop_host)},
    {"observe", ~w(observe)}
  ],
  host:
    ~w(accounts base toolchain access firewall confinement databases objects backups mail platform drift observe),
  tenant: ~w(accounts toolchain confinement storage objects platform escrow drift alerting),
  products: ~w(accounts storage platform escrow),
  # The apt packages a loop host needs on top of the base role's list (`deployment/FR-405`).
  packages: ~w(tmux inotify-tools dbus-user-session zip),
  loop: [
    "base",
    "toolchain",
    "access",
    "databases",
    {"confinement", "kernel_facilities"},
    {"confinement", "swap"},
    "loop_host",
    "observe"
  ],
  vars: %{
    "lagrange_host_tenant" => "{{ lagrange_host is defined or lagrange_host_owner is defined }}"
  }
}
