if Application.get_env(:lagrange_admin_kit, :endpoint) == LagrangeAdminKit.TestEndpoint do
  defmodule LagrangeAdminKit.TestEndpoint do
    @moduledoc "The kit mounted with its own routes alone, where no product mounts it."
    use LagrangeAdminKit.Endpoint,
      otp_app: :lagrange_admin_kit,
      router: LagrangeAdminKit.Router,
      product_admin: nil,
      studio: {:lagrange_admin_kit, LagrangeAdminKit.TestStudio},
      gallery: {:lagrange_admin_kit, LagrangeAdminKit.TestGallery}
  end
end
