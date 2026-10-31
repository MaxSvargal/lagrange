%{
  extension: Lagrange.Hosting.Extension,
  roles: [
    {"builder_storage", ~w(storage builder_storage)},
    {"sandbox_prewarm", ~w(runtime sandbox_prewarm)},
    {"builder_platform", ~w(platform builder_platform)},
    {"registry", ~w(registry)}
  ],
  parts: %{"confinement" => ["sandbox_confinement"], "databases" => ["sandbox_databases"]},
  vars: %{
    "lagrange_pgb_socket_dir" => "/run/{{ lagrange_product }}-db",
    "lagrange_pgb_port" => 6432,
    "lagrange_provisioner_role" => "lagrange_provisioner",
    "lagrange_platform_capabilities" =>
      ~w(resource_limits filesystem_confinement privilege_separation network_restriction disk_quota),
    "lagrange_release_env_required" => [
      "AXONN_SANDBOX_REAP_RECLAIM=true",
      "AXONN_RUN_HISTORY_COMPACTION_ENABLED=true",
      "AXONN_IDLE_STOP_ENABLED=true"
    ],
    "lagrange_slot_ready_ask" => "/internal/tls/authorize?domain=readiness.invalid"
  }
}
