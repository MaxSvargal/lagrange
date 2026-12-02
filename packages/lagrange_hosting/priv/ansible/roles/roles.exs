%{
  extension: Lagrange.Hosting.Extension,
  # The probe `release.sh` starts before a switch (`deployment/FR-277`).
  cutover: ["start %{product}-probe@%{slot}.service"],
  release_env: "release_env/hosting.env.j2",
  # The gateway role, and the launch key the platform holds for it (`deployment/FR-280`).
  gateway: [link: [{"gateway", "platform_key"}], roles: ["gateway"]],
  roles: [
    {"builder_storage", ~w(storage builder_storage)},
    {"sandbox_prewarm", ~w(runtime sandbox_prewarm)},
    {"builder_platform", ~w(platform builder_platform)}
  ],
  deploy: [
    after_build: ["priv/bin/gateway-build.sh"],
    before_cutover: ["priv/bin/gateway-upgrade.sh"],
    root_steps: ["priv/bin/gateway-switch.sh"],
    commands: %{"gateway" => "priv/bin/gateway-switch.sh"}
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
    "lagrange_gateway_unit" => "ex-sandbox-gateway.service",
    "lagrange_gateway_root" => "/opt/{{ lagrange_product }}/gateway",
    # `deployment/FR-203/S6`: a reload drops the runtime routes; the reconciler puts them back.
    "lagrange_caddy_after_reload" => [
      [
        "sh",
        "-c",
        ~S(grep -qsxE 'LAGRANGE_CADDY_RECONCILER=(0|false)' "$1" || echo 'Lagrange.Hosting.Routing.CaddyReconciler.request()' | LAGRANGE_PRODUCT="$2" "$3/bin/host-eval.sh"),
        "sh",
        "/etc/{{ lagrange_product }}/{{ lagrange_product }}.env",
        "{{ lagrange_product }}",
        "{{ lagrange_deploy_lib }}"
      ]
    ]
  },
  # The sandbox edge (`deployment/FR-236`).
  edge: %{
    site: "edge/sandboxes.caddy.j2",
    env: "edge/sandboxes.env.j2",
    settings: %{
      "base_domain" => :host_name,
      "tls_issuer" => {:one_of, ~w(acme internal)},
      "tls_issuer_lifetime" => :duration
    },
    required: ["base_domain"],
    exclusive: true,
    catch_all: true,
    runtime_routes: %{server: "srv0"},
    globals: ~w(on_demand_tls.ask servers.ask metrics.per_host admin persist_config),
    contract: %{
      "ask_port" => 4009,
      "ask_path" => "/internal/tls/authorize",
      "slot_offsets" => %{"platform" => 0, "ask" => 1, "frame" => 2, "gallery" => 4, "admin" => 5}
    }
  }
}
