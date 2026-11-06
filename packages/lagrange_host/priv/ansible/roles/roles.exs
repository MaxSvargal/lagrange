%{
  roles: [
    {"accounts", ~w(accounts)},
    {"base", ~w(base)},
    {"toolchain", ~w(buildtools toolchain)},
    {"access", ~w(access)},
    {"firewall", ~w(firewall)},
    {"confinement", ~w(confinement)},
    {"storage", ~w(storage)},
    {"databases", ~w(databases)},
    {"objects", ~w(objects)},
    {"backups", ~w(backups)},
    {"platform", ~w(platform)},
    {"escrow", ~w(never escrow)},
    {"drift", ~w(drift)},
    {"alerting", ~w(alerting)}
  ],
  host:
    ~w(accounts base toolchain access firewall confinement databases objects backups platform drift),
  tenant: ~w(accounts toolchain confinement storage objects platform escrow drift alerting),
  products: ~w(accounts storage platform escrow),
  vars: %{
    "lagrange_host_tenant" => "{{ lagrange_host is defined or lagrange_host_owner is defined }}"
  }
}
