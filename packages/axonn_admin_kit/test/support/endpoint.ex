if Application.get_env(:axonn_admin_kit, :endpoint) == AxonnAdminKit.TestEndpoint do
  defmodule AxonnAdminKit.TestEndpoint do
    @moduledoc "The kit mounted with its own routes alone, where no product mounts it."
    use AxonnAdminKit.Endpoint,
      otp_app: :axonn_admin_kit,
      router: AxonnAdminKit.Router,
      product_admin: nil,
      studio: {:axonn_admin_kit, AxonnAdminKit.TestStudio},
      gallery: {:axonn_admin_kit, AxonnAdminKit.TestGallery}
  end
end
