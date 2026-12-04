# No roles: the storage extension's part of the edge alone (`deployment/FR-236/S5`).
%{
  edge: %{handle: "edge/store.caddy.j2", contract: %{"objects_port" => 9000}},
  release_env: "release_env/storage.env.j2"
}
