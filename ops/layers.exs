# The layer of every lib file in the umbrella (`platform/FR-024`).
# A path ending in "/" covers its directory; any other path
# covers one file. The longest matching path decides; a file no path covers
# is `:unassigned`.
#
# `capability` holds code two products share; it names the platform and the
# framework, never a product (`platform/FR-045`). `product` is keyed by product
# name; one product naming another is a violation (`platform/FR-044`). `ceiling`
# is the violation count the `layers` gate allows; it only goes down
# (`platform/FR-046`).
#
# A package's role is the layer that names its directory (`platform/FR-011`).
# `tenant_runtime` and `platform_client` sit below `framework` and above
# `library`; a tenant application installs only those three.
#
# A product file may name a package module whose moduledoc tier is public or
# extension, or one a context exports in `ops/contexts.exs` (`platform/FR-060`).
%{
  mode: :blocking,
  ceiling: 0,
  layers: [
    library: [
      "packages/axonn_resource/",
      "packages/axonn_site/",
      "packages/axonn_fonts/",
      "packages/axonn_media/",
      "packages/axonn_browser/",
      "packages/axonn_canvas/",
      "packages/axonn_payments/",
      "packages/axonn_test_kit/",
      "packages/axonn_host/",
      "packages/gatehouse/",
      "packages/gatehouse_openspec/"
    ],
    tenant_runtime: [
      "packages/axonn_app/",
      "packages/axonn_gen/"
    ],
    platform_client: [
      "packages/axonn_ai/"
    ],
    platform: [
      "packages/axonn_platform/",
      "packages/axonn_model_access/"
    ],
    framework: [
      "packages/axonn_engine/",
      "packages/axonn_admin_kit/",
      "packages/axonn_observability/",
      "packages/axonn_test_kit_web/",
      "packages/axonn_web_kit/"
    ],
    capability: [],
    product: %{
      reelsberry: ["apps/reelsberry/lib/"],
      axonn: [
        "apps/axonn/lib/axonn.ex",
        "apps/axonn/lib/axonn/application.ex",
        "apps/axonn/lib/axonn/application/",
        "apps/axonn/lib/axonn/build/",
        "apps/axonn/lib/axonn/design/",
        "apps/axonn/lib/axonn/hosting/",
        "apps/axonn/lib/axonn/release/",
        "apps/axonn/lib/axonn/release.ex",
        "apps/axonn/lib/axonn/repo.ex",
        "apps/axonn/lib/axonn/routing/",
        "apps/axonn/lib/axonn/studio/",
        "apps/axonn/lib/axonn/studio.ex",
        "apps/axonn/lib/mix/",
        "apps/axonn_admin/lib/",
        "apps/axonn_web/lib/axonn_web/plugs/cold_start.ex",
        "apps/axonn_web/lib/axonn_web/plugs/front_door.ex",
        "apps/axonn_web/lib/"
      ]
    }
  ]
}
