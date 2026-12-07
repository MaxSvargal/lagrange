if Mix.env() == :test do
  defmodule Lagrange.Examples.Golden do
    @moduledoc """
    Checks a printed form against its golden file (`verification/FR-1245`):
    the form is rendered from its declared state, each volatile field's
    printed value is replaced by `<field>`, and the bytes are compared with
    `test/golden/<Resource>.<name>.form`. A difference prints the first
    differing line of both. Under `mix lagrange.golden.write`, which `mix fix`
    runs, the file is re-recorded when the diff touches the form's module or
    the resource, and left alone otherwise.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Gate, Given, Product}

    @doc "The golden file of `golden` of `resource` under `dir`."
    @spec path(module(), map(), Path.t()) :: Path.t()
    def path(resource, golden, dir \\ "test/golden"),
      do: Path.join(dir, "#{inspect(resource)}.#{golden.name}.form")

    @doc """
    Checks `golden`; raises on a difference. `product:`, `dir:`, `write:`
    (default whether the write task runs) and `touched:` (paths or modules,
    or `:all`; default the diff's).
    """
    @spec check!(module(), map(), keyword()) :: :ok
    def check!(resource, golden, opts \\ []) do
      path = path(resource, golden, Keyword.get(opts, :dir, "test/golden"))
      form = render(resource, golden, opts)

      case File.read(path) do
        {:ok, ^form} -> :ok
        found -> differ(found, form, path, resource, golden, opts)
      end
    end

    defp differ(found, form, path, resource, golden, opts) do
      cond do
        write?(opts) and (found == {:error, :enoent} or touched?(resource, golden, opts)) ->
          File.mkdir_p!(Path.dirname(path))
          File.write!(path, form)

        found == {:error, :enoent} ->
          flunk(
            resource,
            golden,
            "no golden file #{path}; record it with mix lagrange.golden.write"
          )

        true ->
          {:ok, recorded} = found
          flunk(resource, golden, difference(recorded, form, path))
      end
    end

    defp write?(opts),
      do: Keyword.get(opts, :write, Lagrange.Env.get("LAGRANGE_GOLDEN_WRITE") == "1")

    defp touched?(resource, %{render: {module, _fun}}, opts) do
      opts = [gate: :precommit] ++ Keyword.take(opts, [:touched])
      Enum.any?([module, resource], &Gate.selected?(&1, opts))
    end

    defp render(
           resource,
           %{render: {module, fun}, state: state, volatile: volatile} = golden,
           opts
         ) do
      tenant = Product.impl(opts[:product]).tenant([])
      {resource, attributes} = Given.record({resource, state}, resource)
      record = Given.seed(resource, attributes, tenant)

      {text, printed} =
        case apply(module, fun, [record]) do
          {text, printed} ->
            {text, printed}

          text ->
            {text, record |> Map.take(volatile) |> Map.new(fn {k, v} -> {k, to_string(v)} end)}
        end

      Enum.reduce(volatile, IO.iodata_to_binary(text), fn field, text ->
        value = Map.get(printed, field)

        if value in [nil, ""] or not String.contains?(text, value),
          do:
            flunk(
              resource,
              golden,
              "the form prints no value of its volatile field #{inspect(field)}"
            ),
          else: String.replace(text, value, "<#{field}>")
      end)
    end

    defp difference(recorded, form, path) do
      [was, now] = for text <- [recorded, form], do: String.split(text, "\n")
      lines = max(length(was), length(now))
      at = Enum.find(0..(lines - 1), &(Enum.at(was, &1) != Enum.at(now, &1)))

      "line #{at + 1} of #{path} is #{inspect(Enum.at(was, at))}, " <>
        "the form prints #{inspect(Enum.at(now, at))}"
    end

    defp flunk(resource, golden, why) do
      raise ExUnit.AssertionError,
        message: "#{inspect(resource)}: golden #{inspect(golden.name)}: #{why}"
    end
  end
end
