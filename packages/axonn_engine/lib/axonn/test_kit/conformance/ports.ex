if Mix.env() == :test do
  defmodule Axonn.Ports.Conformance do
    @moduledoc """
    Every port's conformance suites, read from the suites' own declarations
    (`verification/FR-037`). A suite declares what it checks:

        use Axonn.Ports.Conformance, port: :meter, adapter: MyApp.Meter, tier: :every_push
        use Axonn.Ports.Conformance, port: :meter, adapter: Axonn.Engine.Meter.Fake

    A suite whose adapter is a fake counts as the port's fake suite whatever
    its tier; a port with no real adapter suite declares `reason:` instead.
    Paths are from the repository root.
    """

    use Boundary, top_level?: true, check: [in: false, out: false]
    @moduledoc tier: :internal

    @type declaration :: %{
            port: atom(),
            adapter: module() | nil,
            tier: atom() | nil,
            reason: String.t() | nil,
            file: String.t()
          }
    @type entry :: %{
            port: atom(),
            fake: [String.t()],
            live: [%{file: String.t(), tier: atom()}],
            reason: String.t() | nil
          }

    @suites ["apps/*/test/**/*_test.exs", "packages/*/test/**/*_test.exs"]

    defmacro __using__(opts) do
      quote bind_quoted: [opts: opts] do
        Module.register_attribute(__MODULE__, :conformance, accumulate: true, persist: true)
        @conformance Map.new(opts)
      end
    end

    @doc false
    @spec entries() :: [entry()]
    def entries, do: entries(declarations(root()))

    @doc false
    @spec entries([declaration()]) :: [entry()]
    def entries(declarations) do
      declarations
      |> Enum.group_by(& &1.port)
      |> Enum.sort_by(fn {port, _} -> port end)
      |> Enum.map(fn {port, declared} ->
        {live, fake} = Enum.split_with(declared, &live?/1)

        %{
          port: port,
          fake: fake |> Enum.map(& &1.file) |> Enum.uniq() |> Enum.sort(),
          live: live |> Enum.map(&%{file: &1.file, tier: &1.tier}) |> Enum.uniq() |> Enum.sort(),
          reason: Enum.find_value(declared, & &1.reason)
        }
      end)
    end

    @doc false
    @spec unchecked([entry()]) :: [%{port: atom(), fake: [String.t()]}]
    def unchecked(entries) do
      for %{live: [], reason: reason} = entry <- entries,
          reason in [nil, ""],
          do: %{port: entry.port, fake: entry.fake}
    end

    @doc "Each port's entry as one fake suite and at most one real adapter suite."
    @spec ports() :: [map()]
    def ports do
      for entry <- entries() do
        live = List.first(entry.live)

        %{
          port: entry.port,
          fake: List.first(entry.fake),
          live: live && live.file,
          tier: live && live.tier,
          reason: entry.reason
        }
      end
    end

    @doc "The ports among `keys` with no entry."
    @spec missing([atom()]) :: [atom()]
    def missing(keys) do
      registered = MapSet.new(entries(), & &1.port)
      Enum.reject(keys, &MapSet.member?(registered, &1))
    end

    @doc "The port keys `Axonn.Engine.Binding` is called with under the app's and the engine package's `lib`."
    @spec bound(Path.t()) :: [atom()]
    def bound(root) do
      for lib <- ["apps/axonn/lib", "packages/axonn_engine/lib"],
          path <- Path.wildcard(Path.join([root, lib, "**/*.ex"])),
          [_, key] <- Regex.scan(~r/Binding\.(?:impl|call)\(:(\w+)/, File.read!(path)),
          uniq: true,
          do: String.to_atom(key)
    end

    @doc false
    @spec declarations(Path.t()) :: [declaration()]
    def declarations(root) do
      for pattern <- @suites,
          path <- Path.wildcard(Path.join(root, pattern)),
          source = File.read!(path),
          String.contains?(source, "Axonn.Ports.Conformance"),
          opts <- declared(source),
          do: declaration(opts, Path.relative_to(path, root))
    end

    defp declared(source) do
      {_ast, found} =
        source
        |> Code.string_to_quoted!()
        |> Macro.prewalk([], fn
          {:use, _, [{:__aliases__, _, [:Axonn, :Ports, :Conformance]}, opts]} = node, acc ->
            {node, [opts | acc]}

          node, acc ->
            {node, acc}
        end)

      Enum.reverse(found)
    end

    defp declaration(opts, file) do
      opts = Map.new(opts, fn {key, value} -> {key, literal(value)} end)

      %{
        port: opts[:port],
        adapter: opts[:adapter],
        tier: opts[:tier],
        reason: opts[:reason],
        file: file
      }
    end

    defp literal({:__aliases__, _, parts}), do: Module.concat(parts)
    defp literal({:<>, _, [left, right]}), do: literal(left) <> literal(right)
    defp literal(value), do: value

    defp live?(%{tier: nil}), do: false
    defp live?(%{adapter: adapter}), do: not fake?(adapter)

    defp fake?(nil), do: true

    defp fake?(adapter),
      do: adapter |> Module.split() |> List.last() |> String.starts_with?("Fake")

    defp root do
      case Axonn.Config.get_env(:axonn_engine, __MODULE__, [])[:root] do
        nil -> project_root(File.cwd!(), File.cwd!())
        root -> root
      end
    end

    defp project_root(dir, found) do
      found = if File.regular?(Path.join(dir, "mix.exs")), do: dir, else: found
      parent = Path.dirname(dir)

      if File.exists?(Path.join(dir, ".git")) or parent == dir,
        do: found,
        else: project_root(parent, found)
    end
  end
end
