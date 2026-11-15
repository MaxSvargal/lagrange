defmodule Lagrange.Promoted.InjectCredentialsNotOsEnv.Read do
  @moduledoc "Reads one variable through the reader from a process the caller starts."

  @env Module.concat([Lagrange, Env])

  def from_a_process(name) do
    fn -> apply(@env, :get, [name]) end
    |> Task.async()
    |> Task.await()
  end

  def declare(env), do: apply(Module.concat([LagrangeTestKit, Env]), :with_env, [env])
end

defmodule Lagrange.Promoted.InjectCredentialsNotOsEnv.LeftTest do
  @moduledoc "Promoted out of `inject-credentials-not-os-env` (`testing/FR-049`): the first of two async modules declaring the same variable."
  use ExUnit.Case, async: true

  alias Lagrange.Promoted.InjectCredentialsNotOsEnv.Read

  @name "AXONN_CONTRACT_DECLARED_ENV"

  describe "testing/FR-049/S1" do
    @describetag subject: "testing/FR-049/S1/left-reads-its-value"
    test "the left test's process reads the left value" do
      Read.declare(%{@name => "left"})
      Enum.each(1..:rand.uniform(5), fn _ -> :erlang.yield() end)
      assert Read.from_a_process(@name) == "left"
      Enum.each(1..200, fn _ -> :erlang.yield() end)
      assert Read.from_a_process(@name) == "left"
      assert System.get_env(@name) == nil
    end
  end
end

defmodule Lagrange.Promoted.InjectCredentialsNotOsEnv.RightTest do
  @moduledoc "Promoted out of `inject-credentials-not-os-env` (`testing/FR-049`): the second of two async modules declaring the same variable."
  use ExUnit.Case, async: true

  alias Lagrange.Promoted.InjectCredentialsNotOsEnv.Read

  @name "AXONN_CONTRACT_DECLARED_ENV"

  describe "testing/FR-049/S1" do
    @describetag subject: "testing/FR-049/S1/right-reads-its-value"
    test "the right test's process reads the right value" do
      Read.declare(%{@name => "right"})
      Enum.each(1..:rand.uniform(5), fn _ -> :erlang.yield() end)
      assert Read.from_a_process(@name) == "right"
      Enum.each(1..200, fn _ -> :erlang.yield() end)
      assert Read.from_a_process(@name) == "right"
      assert System.get_env(@name) == nil
    end

    @tag subject:
           "testing/FR-049/S1/right-reads-its-value/variable-declared-unset-reads-unset-over"
    test "a variable declared unset reads as unset over the node's value" do
      Read.declare(%{"PATH" => nil})
      assert Read.from_a_process("PATH") == nil
      assert apply(Module.concat([Lagrange, Env]), :get, ["PATH", "fallback"]) == "fallback"
      refute Map.has_key?(apply(Module.concat([Lagrange, Env]), :all, []), "PATH")
      assert is_binary(System.get_env("PATH"))
    end
  end
end

defmodule Lagrange.Promoted.InjectCredentialsNotOsEnv.EmptyProviderTest do
  @moduledoc "Promoted out of `inject-credentials-not-os-env` (`testing/FR-049`): the empty provider supplies nothing the OS env holds. The offline golden replay is graded by `Axonn.Eval.GoldenSetOfflineTest`."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Promoted.InjectCredentialsNotOsEnv.Read

  @credentials Module.concat([Lagrange, ModelAccess, Credentials])

  describe "testing/FR-049/S2" do
    @describetag subject: "testing/FR-049/S2/empty-provider-supplies-nothing"
    test "the empty provider supplies nothing the OS env holds" do
      Read.declare(%{"CLAUDE_CODE_OAUTH_TOKEN" => "contract-oauth-credential"})

      assert apply(Module.concat(@credentials, Env), :fetch, ["CLAUDE_CODE_OAUTH_TOKEN"]) ==
               {:ok, "contract-oauth-credential"}

      assert apply(Module.concat(@credentials, None), :fetch, ["CLAUDE_CODE_OAUTH_TOKEN"]) ==
               :error

      with_config(:lagrange_model_access, [{@credentials, Module.concat(@credentials, None)}])

      assert Lagrange.ModelAccess.Cli.Invoke.credentials_from_env(["CLAUDE_CODE_OAUTH_TOKEN"]) ==
               []

      assert Lagrange.ModelAccess.Cli.Env.dev_credential_env(["CLAUDE_CODE_OAUTH_TOKEN"]) == []
    end
  end
end

defmodule Lagrange.Promoted.InjectCredentialsNotOsEnv.TestEnvTest do
  @moduledoc """
  Promoted out of `inject-credentials-not-os-env` (`testing/FR-049`): the default provider resolves what the lookup resolved before,
  and `:prod` compiles no overlay read.
  """
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  @moduletag slow: "compiles a :prod reader"

  alias Lagrange.ModelAccess.Cli.Invoke
  alias Lagrange.Promoted.InjectCredentialsNotOsEnv.Read

  @model Module.concat([Lagrange, Engine, Roles, Model])

  @operator "CLAUDE_CODE_OAUTH_TOKEN"
  @org_key "ANTHROPIC_API_KEY"
  @dev_grant "AXONN_CONTRACT_DEV_GRANT"

  defp before(env, names, opts) do
    getenv = &Map.get(env, &1)

    operator =
      names[:operator]
      |> Enum.map(&{&1, getenv.(&1)})
      |> Enum.reject(fn {_name, value} -> is_nil(value) or value == "" end)

    ambient =
      names[:ambient]
      |> Enum.map(&{&1, getenv.(&1)})
      |> Enum.reject(fn {_name, value} -> is_nil(value) end)

    build =
      Enum.flat_map(names[:build], fn name ->
        case getenv.(name) do
          "" -> []
          value when is_binary(value) -> [{name, value}]
          nil -> []
        end
      end)

    Invoke.opts(opts, operator: operator, ambient: ambient, build: build)
  end

  describe "testing/FR-049/S3" do
    @describetag subject: "testing/FR-049/S3"
    test "every combination of operator credential, organisation key and dev grant resolves as before" do
      model = Lagrange.Config.get_env(:lagrange_engine, @model, [])

      with_config(:lagrange_engine, [
        {@model, Keyword.put(model, :dev_ambient_credentials?, true)}
      ])

      names = [operator: [@operator], ambient: [@operator, @org_key], build: [@dev_grant]]

      for operator <- [nil, "", "operator-credential"],
          org_key <- [nil, "organisation-key"],
          dev_grant <- [nil, "", "dev-grant-credential"],
          funded_by_org? <- [false, true] do
        env = %{@operator => operator, @org_key => org_key, @dev_grant => dev_grant}
        Read.declare(env)

        opts =
          if funded_by_org? and org_key,
            do: [env: [{@org_key, org_key}], platform_credentials: false],
            else: []

        sources = apply(Invoke, :credential_sources, [names])

        assert Invoke.opts(opts, sources) == before(env, names, opts),
               "operator #{inspect(operator)}, organisation key #{inspect(org_key)}, " <>
                 "dev grant #{inspect(dev_grant)}, funded by the organisation: #{funded_by_org?}"
      end
    end
  end

  describe "testing/FR-049/S4" do
    @describetag subject: "testing/FR-049/S4"
    test "compiled for :prod, the reader contains no declared-env lookup" do
      source = Lagrange.Env.module_info(:compile)[:source] |> to_string() |> File.read!()

      assert source =~ "Mix.env()"

      # `Mix.env/1` is the node's: setting it here moves every async test's build path.
      prod =
        source
        |> String.replace("defmodule Lagrange.Env do", "defmodule Axonn.Promoted.ProdEnv do")
        |> String.replace("Mix.env()", ":prod")

      [{module, beam}] = Code.compile_string(prod)

      {:ok, {_, [imports: imports]}} = :beam_lib.chunks(beam, [:imports])
      called = imports |> Enum.map(&elem(&1, 0)) |> Enum.uniq()
      refute Lagrange.Config in called
      refute Lagrange.Owner in called
      refute {:erlang, :process_info, 2} in imports

      Read.declare(%{"AXONN_CONTRACT_PROD_ENV" => "declared"})
      assert module.get("AXONN_CONTRACT_PROD_ENV") == nil
      refute Map.has_key?(module.all(), "AXONN_CONTRACT_PROD_ENV")
    end
  end
end
