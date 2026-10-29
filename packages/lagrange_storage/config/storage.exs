import Config

config :lagrange_storage, ash_domains: [Lagrange.Assets]

config :lagrange_storage, Lagrange.Assets.Asset,
  project_resource: Lagrange.Platform.Standalone.Project,
  project_table: "hosting_projects"

if config_env() == :test do
  config :lagrange_storage, Lagrange.Storage.Filesystem,
    root: Path.expand("../tmp/test-tenant-storage", __DIR__)

  config :lagrange_storage, Lagrange.Storage.Objects,
    endpoint:
      System.get_env("LAGRANGE_OBJECTS_ENDPOINT") || System.get_env("AXONN_OBJECTS_ENDPOINT") ||
        "http://127.0.0.1:9002",
    bucket:
      System.get_env("LAGRANGE_OBJECTS_BUCKET") || System.get_env("AXONN_OBJECTS_BUCKET") ||
        "axonn-test-assets",
    region:
      System.get_env("LAGRANGE_OBJECTS_REGION") || System.get_env("AXONN_OBJECTS_REGION") ||
        "garage",
    access_key_id:
      System.get_env("LAGRANGE_OBJECTS_ACCESS_KEY_ID") ||
        System.get_env("AXONN_OBJECTS_ACCESS_KEY_ID") || "GKaxonndev",
    secret_access_key:
      System.get_env("LAGRANGE_OBJECTS_SECRET_ACCESS_KEY") ||
        System.get_env("AXONN_OBJECTS_SECRET_ACCESS_KEY") || "axonndevsecretkey"
end
