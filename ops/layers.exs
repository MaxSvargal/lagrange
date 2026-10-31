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
      "packages/lagrange_resource/",
      "packages/live_optimistic/",
      "packages/lagrange_site/",
      "packages/lagrange_fonts/",
      "packages/lagrange_browser/",
      "packages/lagrange_canvas/",
      "packages/lagrange_payments/",
      "packages/lagrange_test_kit/",
      "packages/lagrange_host/",
      "packages/gatehouse/",
      "packages/gatehouse_openspec/"
    ],
    tenant_runtime: [
      "packages/lagrange_app/",
      "packages/lagrange_gen/"
    ],
    platform_client: [
      "packages/lagrange_ai/"
    ],
    platform: [
      "packages/lagrange_kernel/",
      "packages/lagrange_billing/",
      "packages/lagrange_storage/",
      "packages/lagrange_platform/"
    ],
    framework: [
      "packages/lagrange_engine/",
      "packages/lagrange_admin_kit/",
      "packages/lagrange_model_access/",
      "packages/lagrange_observability/",
      "packages/lagrange_test_kit_web/",
      "packages/lagrange_web_kit/",
      "packages/lagrange_hosting/"
    ],
    capability: [],
    product: %{}
  ]
}
