defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures do
  @moduledoc """
  Fixture declarations shared by this change's graders, kept as source and
  compiled on first use, so a grader fails on an assertion while the
  framework they need does not exist yet.

  `ledger`: an ETS resource with declared outcomes, ensures and an
  untested reason. `note`: a tenant-isolated ETS resource. `flows`: step
  bodies, checks and two flows.
  """

  @prefix "Axonn.Promoted.SpecifyCodeWithContractsAndExamples.Fx"

  @ledger """
  defmodule __FX__.Checks do
    def balance_dropped?(record, changeset) do
      record.balance == changeset.data.balance - Ash.Changeset.get_argument(changeset, :amount)
    end
  end

  defmodule __FX__.Changes.Move do
    use Ash.Resource.Change

    def change(changeset, opts, _context) do
      case Ash.Changeset.get_argument(changeset, :amount) do
        amount when is_integer(amount) ->
          balance = changeset.data.balance + opts[:sign] * amount
          Ash.Changeset.force_change_attribute(changeset, :balance, balance)

        _ ->
          changeset
      end
    end
  end

  defmodule __FX__.Setup do
    def note(built) do
      send(self(), {:setup_ran, built})
      Map.put(built, :noted, true)
    end
  end

  defmodule __FX__.Domain do
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule __FX__.Ledger do
    use Ash.Resource,
      domain: __FX__.Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Lagrange.Resource.Verification]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:balance, :integer, allow_nil?: false, default: 0, public?: true)
    end

    actions do
      defaults([:read, create: [:balance]])

      update :withdraw do
        require_atomic?(false)
        argument(:amount, :integer, allow_nil?: false, constraints: [min: 1])
        change({__FX__.Changes.Move, sign: -1})
      end

      update :withdraw_broken do
        require_atomic?(false)
        argument(:amount, :integer, allow_nil?: false, constraints: [min: 1])
        change({__FX__.Changes.Move, sign: 1})
      end

      update :deposit do
        require_atomic?(false)
        argument(:amount, :integer, allow_nil?: false, constraints: [min: 1])
        change({__FX__.Changes.Move, sign: 1})
      end

      update :refund do
        require_atomic?(false)
        argument(:amount, :integer, allow_nil?: false)
        change({__FX__.Changes.Move, sign: 1})
      end

      update :audit do
        require_atomic?(false)
      end
    end

    verification do
      outcomes(:withdraw, [:ok, {:invalid, :amount}])
      ensures(:withdraw, {__FX__.Checks, :balance_dropped?})
      outcomes(:withdraw_broken, [:ok])
      ensures(:withdraw_broken, {__FX__.Checks, :balance_dropped?})
      outcomes(:deposit, [:ok])
      untested(:refund, "exercised only through the billing provider's sandbox")
    end
  end
  """

  @note """
  defmodule __FX__.Note do
    use Ash.Resource,
      domain: __FX__.Domain,
      data_layer: Ash.DataLayer.Ets,
      authorizers: [Ash.Policy.Authorizer],
      extensions: [Lagrange.Resource, Lagrange.Resource.Verification]

    ets do
      private?(true)
    end

    tenant_isolation do
      isolated?(true)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
      attribute(:body, :string, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read, create: [:tenant_id, :body]])

      update :edit do
        accept([:body])
      end
    end

    policies do
      policy always() do
        authorize_if(expr(tenant_id == ^context(:tenant_id)))
      end
    end

    verification do
      outcomes(:edit, [:ok])
    end
  end
  """

  @flows """
  defmodule __FX__.Bodies.Mark do
    def run(_state, context), do: {:ok, %{"step" => to_string(context.step)}}
    def compensate(_state, _context), do: :ok
  end

  defmodule __FX__.Bodies.Stamp do
    def run(_state, context), do: {:ok, %{"now" => context.now}}
  end

  defmodule __FX__.Bodies.Lookup do
    def run(state, _context) do
      {:ok, txt} = Lagrange.Verification.Resolver.txt(state["input"]["name"])
      {:ok, %{"txt" => txt}}
    end
  end

  defmodule __FX__.Bodies.Halve do
    def run(state, _context) do
      n = state["input"]["n"]
      :telemetry.execute([:contract_verification, :halve], %{count: 1}, %{n: n})
      {:ok, %{"half" => div(n, 2)}}
    end

    def positive_n?(state, _context), do: is_integer(state["input"]["n"]) and state["input"]["n"] > 0
  end

  defmodule __FX__.Bodies.Size do
    def large?(state, _context), do: state["input"]["n"] > 5
  end

  defmodule __FX__.Flows.Branchy do
    use Lagrange.Engine.Flow

    conversation(false)
    capacity(holds_tenant_slot?: false)

    flow do
      branch :size, when: [large: {__FX__.Bodies.Size, :large?}], else: :small
      step :large, run: __FX__.Bodies.Mark, next: :complete
      step :small, run: __FX__.Bodies.Mark, compensate: __FX__.Bodies.Mark
    end
  end

  defmodule __FX__.Flows.Probes do
    use Lagrange.Engine.Flow

    conversation(false)
    capacity(holds_tenant_slot?: false)

    flow do
      step :stamp, run: __FX__.Bodies.Stamp
      step :lookup, run: __FX__.Bodies.Lookup
      step :halve, run: __FX__.Bodies.Halve, requires: {__FX__.Bodies.Halve, :positive_n?}
    end
  end
  """

  @doc "The fixture namespace, as written in sources."
  def prefix, do: @prefix

  @doc "The full name of fixture module `suffix`, e.g. `fx(\"Ledger\")`."
  def fx(suffix), do: Module.concat([@prefix <> "." <> suffix])

  @doc "Compiles fixture set `name` once per VM: `{:ok, modules}` or `{:error, message}`."
  def ensure(name) when name in [:ledger, :note, :flows] do
    key = {__MODULE__, name}

    case :persistent_term.get(key, nil) do
      nil ->
        result =
          with {:ok, _} <- if(name == :note, do: ensure(:ledger), else: {:ok, []}),
               do: compile(source(name))

        :persistent_term.put(key, result)
        result

      result ->
        result
    end
  end

  @doc "The source of fixture set `name`, with the namespace filled in."
  def source(:ledger), do: fill(@ledger)
  def source(:note), do: fill(@note)
  def source(:flows), do: fill(@flows)

  @doc "Fills `__FX__` in `text` with the fixture namespace."
  def fill(text), do: String.replace(text, "__FX__", @prefix)

  @doc "Compiles `source`: `{:ok, modules}` or `{:error, message}`."
  def compile(source) do
    {:ok, source |> fill() |> Code.compile_string() |> Enum.map(&elem(&1, 0))}
  rescue
    error -> {:error, Exception.message(error)}
  end

  @doc "A module name no other compile in this VM uses."
  def unique(stem), do: "#{@prefix}.#{stem}#{System.unique_integer([:positive])}"

  @doc "The test `module` holds whose `subject` tag is `key`, or nil."
  def test_for(module, key) do
    Enum.find(module.__ex_unit__().tests, &(&1.tags[:subject] == key))
  end

  @doc "Runs `test` in this process with a minimal context."
  def run_test(module, %{name: name}), do: apply(module, name, [%{module: module, test: name}])

  @doc "Runs `fun` with `Lagrange.Verification` in `mode`, restoring the config after."
  def with_mode(mode, fun) do
    old = Lagrange.Config.get_env(:lagrange_resource, Lagrange.Verification.Runtime, [])

    LagrangeTestKit.Config.with_config(:lagrange_resource, %{
      Lagrange.Verification.Runtime => Keyword.put(old, :mode, mode)
    })

    try do
      fun.()
    after
      LagrangeTestKit.Config.with_config(:lagrange_resource, %{
        Lagrange.Verification.Runtime => old
      })
    end
  end
end
