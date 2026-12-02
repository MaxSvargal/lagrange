defmodule Lagrange.Storage.Extension do
  use Lagrange.Boundary, top_level?: true, deps: [Lagrange.Storage.Repository]

  @moduledoc """
  Storage and assets as a product registers them (`platform/FR-072`): the
  workspace session registry and supervisor, the assets domain and its
  migrations, the repository guard as a boot check (`platform/FR-068`), and a
  warning per config key still under `:lagrange_platform`.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def children(_options) do
    [
      {Registry, keys: :unique, name: Lagrange.Storage.Workspace.Session.Registry},
      {DynamicSupervisor,
       strategy: :one_for_one, name: Lagrange.Storage.Workspace.Session.Supervisor}
    ]
  end

  @impl Lagrange.Extension
  def ash_domains, do: [Lagrange.Assets]

  @impl Lagrange.Extension
  def config_keys do
    [
      {:lagrange_storage, Lagrange.Storage.Filesystem,
       [
         root: [
           type: :string,
           variable: "LAGRANGE_STORAGE_ROOT",
           required_in: [:prod],
           former: ["<APP>_TENANT_STORAGE_ROOT"]
         ]
       ]},
      {:lagrange_storage, Lagrange.Storage.Objects,
       [
         endpoint: [
           type: :string,
           variable: "LAGRANGE_OBJECTS_ENDPOINT",
           former: ["<APP>_OBJECTS_ENDPOINT"]
         ],
         bucket: [
           type: :string,
           variable: "LAGRANGE_OBJECTS_BUCKET",
           former: ["<APP>_OBJECTS_BUCKET"]
         ],
         region: [
           type: :string,
           variable: "LAGRANGE_OBJECTS_REGION",
           former: ["<APP>_OBJECTS_REGION"]
         ],
         access_key_id: [
           type: :string,
           variable: "LAGRANGE_OBJECTS_ACCESS_KEY_ID",
           former: ["<APP>_OBJECTS_ACCESS_KEY_ID"]
         ],
         secret_access_key: [
           type: :string,
           variable: "LAGRANGE_OBJECTS_SECRET_ACCESS_KEY",
           former: ["<APP>_OBJECTS_SECRET_ACCESS_KEY"]
         ],
         browser_endpoint: [
           type: :string,
           variable: "LAGRANGE_OBJECTS_BROWSER_ENDPOINT",
           former: ["<APP>_OBJECTS_BROWSER_ENDPOINT"]
         ]
       ]}
    ]
  end

  @impl Lagrange.Extension
  def suite do
    [
      config: [
        {:lagrange_storage, Lagrange.Storage.Filesystem, [root: Path.expand("tmp/storage")]}
      ],
      storage: {:lagrange_storage, Lagrange.Storage.Filesystem}
    ]
  end

  @impl Lagrange.Extension
  def migrations_path, do: Application.app_dir(:lagrange_storage, "priv/repo/migrations")

  @impl Lagrange.Extension
  def boot_checks do
    [
      repository_guard: fn ->
        _ = Lagrange.Storage.Repository.Guard.verify_at_boot!()
        :ok
      end
    ] ++
      Lagrange.Config.moved_key_checks(:lagrange_storage,
        moved_filesystem: Lagrange.Storage.Filesystem,
        moved_objects: Lagrange.Storage.Objects,
        moved_guard: Lagrange.Storage.Repository.Guard
      )
  end
end
