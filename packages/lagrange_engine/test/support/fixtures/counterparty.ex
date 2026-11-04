defmodule Lagrange.Engine.Test.Counterparty do
  @moduledoc "A resource with one attribute marked `sensitive?`, for `model-access/FR-064`."
  use Ash.Resource, domain: nil

  attributes do
    uuid_v7_primary_key(:id)
    attribute(:name, :string, public?: true)
    attribute(:phone, :string, public?: true, sensitive?: true)
  end
end
