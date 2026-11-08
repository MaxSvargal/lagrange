defmodule Lagrange.Resource.Test.ConfigProduct.Dsl do
  @moduledoc false
  use Spark.Dsl.Extension,
    sections: [
      %Spark.Dsl.Section{name: :identity, schema: [name: [type: :string, required: true]]}
    ]
end

defmodule Lagrange.Resource.Test.ConfigProduct.Definition do
  @moduledoc false
  use Spark.Dsl, default_extensions: [extensions: [Lagrange.Resource.Test.ConfigProduct.Dsl]]
end

defmodule Lagrange.Resource.Test.ConfigProduct do
  @moduledoc false
  use Lagrange.Resource.Test.ConfigProduct.Definition

  identity do
    name("Config Product")
  end
end
