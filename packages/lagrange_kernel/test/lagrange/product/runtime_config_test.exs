defmodule Lagrange.Product.RuntimeConfigTest do
  @moduledoc "One call reads the platform's runtime settings (`platform/FR-087`)."
  # Sync: os_env -- the rows read the process environment
  use ExUnit.Case, async: false

  alias Lagrange.Product.Runtime

  defmodule Settings do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys do
      [
        {:lagrange_kernel, nil,
         [top: [type: :string, variable: "FR087_TOP", required_in: [:prod]]]},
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

  @base [
    {"LAGRANGE_BASE_URL", "https://example.test"},
    {"LAGRANGE_IDENTITY_FROM", "Example <noreply@example.test>"},
    {"TOKEN_SIGNING_SECRET", "not-a-secret"},
    {"LAGRANGE_DEIDENTIFICATION_KEY", "not-a-key"},
    {"DATABASE_URL", "ecto://u:p@localhost/x"}
  ]

  setup do
    variables = ["FR087_TOP", "FR087_COUNT", "FR087_BLANK" | Enum.map(@base, &elem(&1, 0))]
    held = for name <- variables, do: {name, System.get_env(name)}
    on_exit(fn -> for {name, value} <- held, do: put(name, value) end)
    for name <- variables, do: System.delete_env(name)
    System.put_env(@base)
    :ok
  end

  defp put(name, nil), do: System.delete_env(name)
  defp put(name, value), do: System.put_env(name, value)

  describe "platform/FR-087/S1" do
    @describetag scenario: "platform/FR-087/S1"

    @tag subject: "platform/FR-087/S1"
    test "each set variable lands at its setting, parsed, and an unset or blank one is left out" do
      System.put_env([{"FR087_TOP", "here"}, {"FR087_COUNT", "3"}, {"FR087_BLANK", ""}])

      config = Runtime.config(Product, :prod)[:lagrange_kernel]

      assert config[:top] == "here"
      assert config[Settings] == [count: 3]
      assert config[:identity_from] == {"Example", "noreply@example.test"}
      assert config[:token_signing_secret] == "not-a-secret"
    end
  end

  describe "platform/FR-087/S2" do
    @describetag scenario: "platform/FR-087/S2"

    @tag subject: "platform/FR-087/S2"
    test "a production boot lacking a required variable fails naming it" do
      assert_raise ArgumentError, ~r/FR087_TOP/, fn -> Runtime.config(Product, :prod) end
    end

    @tag subject: "platform/FR-087/S2/other-environments"
    test "another environment does not require it" do
      assert is_list(Runtime.config(Product, :dev))
    end
  end
end
