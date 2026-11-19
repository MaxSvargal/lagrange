defmodule Lagrange.Product.RuntimeConfigTest do
  @moduledoc "One call reads the platform's runtime settings (`platform/FR-087`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Product.Runtime

  defmodule Settings do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys do
      [
        {:lagrange_kernel, nil,
         [
           top: [
             type: :string,
             variable: "FR087_TOP",
             former: ["FR087_OLD_TOP"],
             required_in: [:prod]
           ]
         ]},
        {:lagrange_kernel, __MODULE__,
         [
           count: [type: :integer, variable: "FR087_COUNT", parse: &String.to_integer/1],
           blank: [type: :string, variable: "FR087_BLANK"],
           fixed: [type: :atom, default: :held]
         ]}
      ]
    end
  end

  defmodule Product do
    @moduledoc false
    use Lagrange.Product, otp_app: :lagrange_kernel

    identity do
      name("FR-087")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Product.RuntimeConfigTest.Settings)
    end
  end

  defmodule Switches do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys do
      [
        {:lagrange_kernel, __MODULE__,
         [
           on: [type: :boolean, variable: "FR087_ON", parse: &(&1 == "true")],
           host: [
             type: :string,
             variable: "FR087_HOST",
             required_in: [:prod],
             parse: &if(Path.type(&1) == :absolute, do: nil, else: &1)
           ],
           socket: [
             type: :string,
             variable: "FR087_HOST",
             required_in: [:prod],
             parse: &if(Path.type(&1) == :absolute, do: &1)
           ]
         ]}
      ]
    end
  end

  defmodule SwitchesProduct do
    @moduledoc false
    use Lagrange.Product, otp_app: :lagrange_kernel

    identity do
      name("FR-087 switches")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Product.RuntimeConfigTest.Switches)
    end
  end

  @base [
    {"LAGRANGE_BASE_URL", "https://example.test"},
    {"LAGRANGE_IDENTITY_FROM", "Example <noreply@example.test>"},
    {"LAGRANGE_TOKEN_SIGNING_SECRET", "not-a-secret"},
    {"LAGRANGE_DEIDENTIFICATION_KEY", "not-a-key"},
    # 32 bytes of 7, base64: not a host's key (`platform/FR-280`).
    {"LAGRANGE_SECRET_KEY", "BwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwc="},
    {"DATABASE_URL", "ecto://u:p@localhost/x"}
  ]

  setup do
    with_env(
      @base ++
        [
          {"FR087_TOP", nil},
          {"FR087_OLD_TOP", nil},
          {"FR087_COUNT", nil},
          {"FR087_BLANK", nil},
          {"FR087_ON", nil},
          {"FR087_HOST", nil}
        ]
    )
  end

  describe "platform/FR-087/S1" do
    @describetag scenario: "platform/FR-087/S1"

    @tag subject: "platform/FR-087/S1"
    test "each set variable lands at its setting, parsed, and an unset or blank one is left out" do
      with_env([{"FR087_TOP", "here"}, {"FR087_COUNT", "3"}, {"FR087_BLANK", ""}])

      config = Runtime.config(Product, :prod)[:lagrange_kernel]

      assert config[:top] == "here"
      assert config[Settings] == [count: 3]
      assert config[:identity_from] == {"Example", "noreply@example.test"}
      assert config[:token_signing_secret] == "not-a-secret"
    end

    @tag subject: "platform/FR-087/S1/a-former-name-still-sets-the-row"
    test "a host that still holds a row's former name sets it, and the current name wins" do
      with_env([{"FR087_OLD_TOP", "kept"}])
      assert Runtime.config(Product, :prod)[:lagrange_kernel][:top] == "kept"

      with_env([{"FR087_TOP", "new"}])
      assert Runtime.config(Product, :prod)[:lagrange_kernel][:top] == "new"
    end

    @tag subject: "platform/FR-087/S1/an-unset-port-leaves-the-listener-to-conf"
    test "an unset PORT leaves http to config/*.exs, and a set one listens on it" do
      endpoint = Lagrange.Platform.Kernel
      with_config(:lagrange_web_kit, endpoint: endpoint)

      with_env([{"PORT", nil}])

      refute Keyword.has_key?(
               Runtime.config(Product, :dev)[:lagrange_kernel][endpoint] || [],
               :http
             )

      with_env([{"PORT", "4100"}])
      assert Runtime.config(Product, :dev)[:lagrange_kernel][endpoint][:http][:port] == 4100
    end

    @tag subject: "platform/FR-087/S1/a-parsed-false-is-kept"
    test "a variable parsed to false sets false, so it overrides a true in config/*.exs" do
      with_env([{"FR087_ON", "false"}])
      assert Runtime.config(SwitchesProduct, :dev)[:lagrange_kernel][Switches] == [on: false]

      with_env([{"FR087_ON", "true"}])
      assert Runtime.config(SwitchesProduct, :dev)[:lagrange_kernel][Switches] == [on: true]
    end
  end

  describe "platform/FR-087/S2" do
    @describetag scenario: "platform/FR-087/S2"

    @tag subject: "platform/FR-087/S2"
    test "a production boot lacking a required variable fails naming it" do
      assert_raise ArgumentError, ~r/FR087_TOP/, fn -> Runtime.config(Product, :prod) end
    end

    @tag scenario: "platform/FR-087/S3"
    @tag subject: "platform/FR-087/S3/whitespace-is-unset"
    test "a required variable holding only whitespace counts as unset" do
      with_env([{"FR087_TOP", " \t\n"}])

      assert_raise ArgumentError, ~r/FR087_TOP/, fn -> Runtime.config(Product, :prod) end
      refute Keyword.has_key?(Runtime.config(Product, :dev)[:lagrange_kernel], :top)
    end

    @tag subject: "platform/FR-087/S2/one-row-of-a-shared-variable-suffices"
    test "required rows that read one variable are satisfied when any of them takes its value" do
      with_env([{"FR087_HOST", "db.example"}])

      assert Runtime.config(SwitchesProduct, :prod)[:lagrange_kernel][Switches] == [
               host: "db.example"
             ]

      with_env([{"FR087_HOST", "/run/db"}])

      assert Runtime.config(SwitchesProduct, :prod)[:lagrange_kernel][Switches] == [
               socket: "/run/db"
             ]

      with_env([{"FR087_HOST", nil}])

      assert_raise ArgumentError, ~r/ FR087_HOST is missing; :prod/, fn ->
        Runtime.config(SwitchesProduct, :prod)
      end
    end

    @tag subject: "platform/FR-087/S2/dev-needs-none"
    test "dev does not require it" do
      assert is_list(Runtime.config(Product, :dev))
    end
  end
end
