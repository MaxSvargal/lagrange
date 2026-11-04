if Mix.env() == :test do
  defmodule LagrangeWeb.Surface.Test do
    use Boundary, check: [in: false, out: false]

    @moduledoc """
    The derived surface suites (`verification/FR-029`): a registry of the
    generic renderers, each with the declarations it draws and the suite
    generated from them, or the reason it has none. `use LagrangeWeb.Surface.Test,
    kind: kind` registers one test per declaration and check, keyed
    `surface:<renderer>:<declaration>/<check>`, so a new declaration is
    tested on the next compile.

    The app lists its renderers, the case module a suite runs in and its
    Gettext backend in its test config:

        config :lagrange_test_kit_web, LagrangeWeb.Surface.Test,
          case: MyAppWeb.ConnCase,
          gettext: MyAppWeb.Gettext,
          renderers: [
            %{kind: :gate_ask, renderer: MyAppWeb.Gate, function: :gate,
              suite: MyAppWeb.Surfaces.GateAskTest, file: "test/surfaces/gate_ask_test.exs",
              reason: nil},
            ...
          ]

    The `:refusal` renderer's module also answers `refusals/0`, the refusal
    templates it draws. The `:screen` entry names the product router and
    more; see `LagrangeWeb.Surface.Test.Screen`. It is required only of an
    app that declares a `LagrangeWeb.Screen`. Its checks are keyed
    `surface:screen:<key>/<action>`. A kind with no renderer carries `suite: nil` and its
    `reason:`.
    """
    @moduledoc tier: :extension

    alias LagrangeWeb.Surface.Test.Gate
    alias LagrangeWeb.Surface.Test.Screen

    @kinds [
      :gate_ask,
      :run_progress,
      :role_word,
      :terminal_cause,
      :refusal,
      :action_form,
      :wall,
      :screen
    ]

    @type kind ::
            :gate_ask
            | :run_progress
            | :role_word
            | :terminal_cause
            | :refusal
            | :action_form
            | :wall
            | :screen
    @type entry :: %{
            kind: kind(),
            renderer: module(),
            function: atom(),
            suite: module() | nil,
            reason: String.t() | nil
          }

    @doc false
    @spec renderers() :: [entry()]
    def renderers do
      for entry <- entries() do
        entry |> Map.drop([:file]) |> Map.put(:suite, entry.suite && suite(entry))
      end
    end

    @doc false
    @spec kinds() :: [kind()]
    def kinds, do: @kinds

    @doc false
    @spec completeness([map()], boolean()) :: :ok | {:error, [{module() | nil, atom()}]}
    def completeness(entries, screens? \\ screens?()) do
      silent =
        for entry <- entries,
            is_nil(entry[:suite]) and entry[:reason] in [nil, ""],
            do: {entry.renderer, entry.kind}

      required = if screens?, do: @kinds, else: @kinds -- [:screen]

      uncovered =
        for kind <- required, not Enum.any?(entries, &(&1.kind == kind)), do: {nil, kind}

      case silent ++ uncovered do
        [] -> :ok
        missing -> {:error, missing}
      end
    end

    defp screens? do
      modules = Application.spec(Mix.Project.config()[:app], :modules) || []
      Enum.any?(modules, &(Code.ensure_loaded?(&1) and function_exported?(&1, :__screen__, 0)))
    end

    @doc false
    @spec suites() :: [module()]
    def suites, do: for(%{suite: suite} = entry <- entries(), suite != nil, do: suite(entry))

    @doc false
    @spec options() :: keyword()
    def options, do: Lagrange.Config.get_env(:lagrange_test_kit_web, __MODULE__, [])

    @doc false
    @spec gettext() :: module()
    def gettext, do: option!(:gettext)

    @doc false
    @spec renderer(kind()) :: {module(), atom()}
    def renderer(kind) do
      entry = Enum.find(entries(), &(&1.kind == kind))
      {entry.renderer, entry.function}
    end

    @doc false
    @spec entry(kind()) :: map()
    def entry(kind), do: Enum.find(entries(), &(&1.kind == kind))

    defp entries, do: option!(:renderers)

    defp option!(key) do
      options()[key] ||
        raise ArgumentError,
              "LagrangeWeb.Surface.Test needs #{key}: in config :lagrange_test_kit_web, LagrangeWeb.Surface.Test"
    end

    # A suite is a test file. When the run has not loaded it, the same suite is
    # defined unregistered under its own name, so it is read and not run, and
    # never collides with the run requiring the file meanwhile.
    defp suite(%{suite: suite, kind: kind}) do
      if Code.ensure_loaded?(suite), do: suite, else: unregistered(suite, kind)
    end

    defp unregistered(suite, kind) do
      module = Module.concat(suite, Unregistered)

      :global.trans({{__MODULE__, module}, self()}, fn ->
        if !Code.ensure_loaded?(module) do
          body = quote do: use(LagrangeWeb.Surface.Test, kind: unquote(kind), register: false)
          Module.create(module, body, Macro.Env.location(__ENV__))
        end
      end)

      module
    end

    @doc false
    @spec declarations(kind()) :: [{String.t(), term()}]
    def declarations(:gate_ask), do: Gate.declarations()
    def declarations(:screen), do: Screen.declarations()
    def declarations(kind), do: LagrangeWeb.Surface.Test.Words.declarations(kind)

    @doc false
    @spec presentations(kind()) :: [atom()]
    def presentations(:gate_ask), do: Gate.presentations()
    def presentations(_kind), do: []

    @doc false
    @spec check(kind(), String.t() | term(), atom(), keyword()) :: :ok | {:error, String.t()}
    def check(kind, key, check, opts \\ []), do: check_kind(kind, key, check, opts)

    defp check_kind(:gate_ask, key, check, opts), do: Gate.check(key, check, opts)
    defp check_kind(:screen, key, action, opts), do: Screen.check(key, action, opts)

    defp check_kind(kind, key, check, opts),
      do: LagrangeWeb.Surface.Test.Words.check(kind, key, check, opts)

    @doc false
    @spec press(String.t(), atom(), keyword()) ::
            {:ok, Lagrange.Engine.Test.Report.t()} | {:error, String.t()}
    defdelegate press(key, action, opts), to: Gate

    @doc false
    @spec untranslated(String.t(), [{String.t(), term()}] | nil) :: [
            %{msgid: String.t(), declaration: String.t()}
          ]
    def untranslated(locale, declarations \\ nil),
      do: Gate.untranslated(locale, declarations || Gate.label_sources())

    @doc false
    @spec tests(kind()) :: [{String.t(), String.t(), atom()}]
    def tests(kind) do
      entry = entry(kind)
      renderer = if kind == :screen, do: "screen", else: inspect(entry.renderer)

      for {key, check} <- planned(kind) do
        {"surface:#{renderer}:#{key}/#{check}", key, check}
      end
    end

    defp planned(:gate_ask), do: Gate.planned()
    defp planned(:screen), do: Screen.planned()
    defp planned(kind), do: LagrangeWeb.Surface.Test.Words.planned(kind)

    defmacro __using__(opts) do
      kind = Keyword.fetch!(opts, :kind)
      register? = Keyword.get(opts, :register, true)

      conn_case =
        Keyword.get_lazy(opts, :case, fn -> options()[:case] end) ||
          raise CompileError,
            description:
              "use LagrangeWeb.Surface.Test needs case: (the case module a suite runs in); pass it " <>
                "to `use` or set it in config :lagrange_test_kit_web, LagrangeWeb.Surface.Test"

      quote do
        use unquote(conn_case), async: true, register: unquote(register?)
        unquote(tests_quoted(kind))
      end
    end

    defp tests_quoted(kind) do
      quote bind_quoted: [kind: kind] do
        for {test_key, key, check} <- LagrangeWeb.Surface.Test.tests(kind) do
          name =
            ExUnit.Case.register_test(__MODULE__, __ENV__.file, __ENV__.line, :test, test_key,
              subject: test_key
            )

          def unquote(name)(context),
            do:
              LagrangeWeb.Surface.Test.run(
                unquote(kind),
                unquote(key),
                unquote(check),
                unquote(test_key),
                context
              )
        end
      end
    end

    @doc false
    def run(kind, key, check, test_key, _context) do
      opts =
        if kind != :screen and check == :answers do
          {_tenant, scope} = Lagrange.Engine.Test.Glue.impl().tenant()
          [scope: scope]
        else
          []
        end

      locales =
        if kind != :screen and check == :refusals,
          do: Gettext.known_locales(gettext()),
          else: [nil]

      for locale <- locales do
        opts = if locale, do: Keyword.put(opts, :locale, locale), else: opts

        case check(kind, key, check, opts) do
          :ok -> :ok
          {:error, message} -> raise ExUnit.AssertionError, message: "#{test_key}: #{message}"
        end
      end

      :ok
    end
  end
end
