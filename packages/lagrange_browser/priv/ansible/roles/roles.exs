%{
  roles: [{"browser", ~w(runtime browser)}],
  release_env: "release_env/browser.env.j2",
  # The browser a sandbox gateway serves (`deployment/FR-280`).
  gateway: [roles: ["browser"]]
}
