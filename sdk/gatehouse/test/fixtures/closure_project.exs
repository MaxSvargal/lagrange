%{
  ".gatehouse.exs" => """
  [
    tests: [
      sources: ["{lib,dev}/**/*.ex"],
      tests: ["test/**/*_test.exs"],
      globals: ["mix.lock", "config/**", "priv/repo/migrations/**"],
      store: "shop-test-passes",
      parts: [core: [""], rest: :rest]
    ]
  ]
  """,
  "mix.lock" => "%{}\n",
  "config/config.exs" => "import Config\n",
  "config/test.exs" => "import Config\n",
  "priv/repo/migrations/20260101000000_init.exs" => "defmodule Init do\nend\n",
  "lib/shop/hosting/a.ex" =>
    "defmodule Shop.Hosting.A do\n  def go, do: Shop.Hosting.B.go()\nend\n",
  "lib/shop/hosting/b.ex" => "defmodule Shop.Hosting.B do\n  def go, do: :ok\nend\n",
  "lib/shop/hosting/c.ex" => "defmodule Shop.Hosting.C do\n  def go, do: :ok\nend\n",
  "lib/shop/engine/store.ex" =>
    "defmodule Shop.Engine.Store do\n  @callback put(term()) :: :ok\nend\n",
  "dev/fakes/engine/store/fake.ex" =>
    "defmodule Shop.Engine.Store.Fake do\n  def put(_), do: :ok\nend\n",
  "lib/shop/release/ports/store.ex" =>
    "defmodule Shop.Release.Ports.Store do\n  def put(_), do: Shop.Hosting.C.go()\nend\n",
  "test/shop/hosting/a_test.exs" =>
    "defmodule Shop.Hosting.ATest do\n  use ExUnit.Case\n  test \"a\", do: Shop.Hosting.A.go()\nend\n",
  "test/shop/hosting/c_test.exs" =>
    "defmodule Shop.Hosting.CTest do\n  use ExUnit.Case\n  @moduletag :machine_global\n  test \"c\", do: Shop.Hosting.C.go()\nend\n",
  "test/shop/engine/store_test.exs" =>
    "defmodule Shop.Engine.StoreTest do\n  use ExUnit.Case\n  test \"s\", do: Shop.Engine.Store\nend\n",
  "docs/readme.md" => "# docs\n"
}
