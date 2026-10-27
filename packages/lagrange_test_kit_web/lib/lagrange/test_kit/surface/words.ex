if Mix.env() == :test do
  defmodule LagrangeWeb.Surface.Test.Words do
    @moduledoc """
    The word kinds of `LagrangeWeb.Surface.Test` (`verification/FR-029`): each
    role a product pipeline declares, each terminal cause, the run-progress
    line and each engine refusal, drawn through its renderer and checked to
    read in every shipped locale as a translation of its English text.
    """

    alias Lagrange.Engine.Pipelines
    alias Lagrange.Engine.Role
    alias Lagrange.Engine.TerminalCause

    @checks [:renders, :translated]

    @doc false
    @spec declarations(atom()) :: [{String.t(), term()}]
    def declarations(:role_word),
      do: for(role <- Role.written(), product?(role), do: {"role:#{role}", role})

    def declarations(:terminal_cause),
      do: for(cause <- TerminalCause.values(), do: {"cause:#{cause}", cause})

    def declarations(:run_progress), do: [{"waiting:generic", :generic}]

    def declarations(:refusal) do
      {declarations, _function} = LagrangeWeb.Surface.Test.renderer(:refusal)

      for {template, keys} <- declarations.refusals(),
          do: {"refusal:#{template}", fill(template, keys)}
    end

    def declarations(_kind), do: []

    @doc false
    @spec planned(atom()) :: [{String.t(), atom()}]
    def planned(kind),
      do: for({key, _value} <- declarations(kind), check <- @checks, do: {key, check})

    @doc false
    @spec check(atom(), String.t() | {String.t(), term()}, atom(), keyword()) ::
            :ok | {:error, String.t()}
    def check(kind, {key, value}, check, opts), do: run(kind, key, value, check, opts)

    def check(kind, key, check, opts) do
      case List.keyfind(declarations(kind), key, 0) do
        {key, value} -> run(kind, key, value, check, opts)
        nil -> {:error, "#{key} is not a #{kind} declaration"}
      end
    end

    defp run(kind, key, value, :renders, opts) do
      case drawn(kind, value, opts[:locale] || "en", opts) do
        text when is_binary(text) and text != "" -> :ok
        text -> {:error, "#{key}: drew #{inspect(text)}"}
      end
    end

    defp run(kind, key, value, :translated, opts) do
      english = drawn(kind, value, "en", opts)

      problems =
        for locale <- Gettext.known_locales(LagrangeWeb.Surface.Test.gettext()),
            locale != "en",
            drawn(kind, value, locale, opts) == english,
            do: "#{key}: #{inspect(english)} has no #{locale} translation"

      if problems == [], do: :ok, else: {:error, Enum.join(problems, "; ")}
    end

    defp run(_kind, key, _value, check, _opts),
      do: {:error, "#{key}: #{inspect(check)} is not a word check"}

    defp drawn(kind, value, locale, opts) do
      gettext = LagrangeWeb.Surface.Test.gettext()
      previous = Gettext.get_locale(gettext)
      Gettext.put_locale(gettext, locale)

      try do
        draw(kind, value, opts[:renderer])
      after
        Gettext.put_locale(gettext, previous)
      end
    end

    defp draw(kind, value, renderer) when is_function(renderer, 1) and kind != :refusal,
      do: renderer.(value)

    defp draw(:role_word, role, nil), do: render(:role_word, [Role, role])
    defp draw(:terminal_cause, cause, nil), do: render(:terminal_cause, [TerminalCause, cause])
    defp draw(:run_progress, :generic, nil), do: render(:run_progress, [])
    defp draw(:refusal, message, nil), do: render(:refusal, [message])
    defp draw(:refusal, message, renderer), do: renderer.(message)

    defp render(kind, args) do
      {module, function} = LagrangeWeb.Surface.Test.renderer(kind)
      apply(module, function, args)
    end

    defp product?(role) do
      module = Pipelines.for_run(%{pipeline: Pipelines.owner(role)})
      source = module.module_info(:compile)[:source] |> to_string()
      String.contains?(source, "/lib/")
    end

    defp fill(template, keys) do
      Enum.reduce(keys, template, fn key, text -> String.replace(text, "%{#{key}}", "5") end)
    end
  end
end
