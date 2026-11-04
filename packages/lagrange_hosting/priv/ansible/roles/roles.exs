%{
  extension: Lagrange.Hosting.Extension,
  roles: [
    {"builder_storage", ~w(storage builder_storage)},
    {"sandbox_prewarm", ~w(runtime sandbox_prewarm)},
    {"builder_platform", ~w(platform builder_platform)}
  ],
  parts: %{"confinement" => ["sandbox_confinement"], "databases" => ["sandbox_databases"]},
  vars: %{
    "lagrange_pgb_socket_dir" => "/run/{{ lagrange_product }}-db",
    "lagrange_pgb_port" => 6432,
    "lagrange_provisioner_role" => "lagrange_provisioner",
    "lagrange_platform_capabilities" =>
      ~w(resource_limits filesystem_confinement privilege_separation network_restriction disk_quota),
    "lagrange_slot_ready_ask" => "/internal/tls/authorize?domain=readiness.invalid",
    "lagrange_descriptor_units" => ["ex-sandbox-gateway.service"],
    "lagrange_gateway_unit" => "ex-sandbox-gateway.service"
  }
}
