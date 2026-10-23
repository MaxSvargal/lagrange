defmodule AxonnAdminKit.TestEndpoint do
  @moduledoc "The endpoint the kit compiles against in its own tests, where no product mounts it."
  use Phoenix.Endpoint, otp_app: :axonn_admin_kit

  @behaviour AxonnAdminKit.Endpoint

  @impl AxonnAdminKit.Endpoint
  def otp_app, do: :axonn_admin_kit

  @impl AxonnAdminKit.Endpoint
  def product_admin, do: nil

  @impl AxonnAdminKit.Endpoint
  def customer_endpoint(_name), do: {:axonn_admin_kit, __MODULE__}
end
