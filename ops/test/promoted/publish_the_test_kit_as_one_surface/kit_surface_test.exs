defmodule Axonn.Promoted.PublishTheTestKitAsOneSurface.KitSurfaceTest do
  @moduledoc """
  Promoted out of the archived change publish-the-test-kit-as-one-surface.
  """
  # guards: unstated -- the kit-surface check fails an undocumented entry or an off-surface kit call
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @kit Path.join(@root, "packages/lagrange_test_kit")
  @practices Path.join(@root, "docs/agents/testing-practices.md")
  @check Ops.KitSurface

  @moduletag :tmp_dir

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp surface do
    {_ast, rows} =
      @kit
      |> Path.join("lib/lagrange_test_kit.ex")
      |> File.read!()
      |> Code.string_to_quoted!()
      |> Macro.prewalk(nil, fn
        {:@, _, [{:surface, _, [literal]}]} = node, nil -> {node, literal}
        node, acc -> {node, acc}
      end)

    if rows, do: elem(Code.eval_quoted(rows), 0), else: flunk("LagrangeTestKit has no @surface")
  end

  defp kit(opts) do
    if Code.ensure_loaded?(@check) and function_exported?(@check, :kit, 1),
      do: apply(@check, :kit, [opts]),
      else: flunk("Ops.KitSurface.kit/1 is not defined")
  end

  defp check_kit!(opts) do
    if Code.ensure_loaded?(@check) and function_exported?(@check, :check_kit, 1),
      do: apply(@check, :check_kit, [opts]),
      else: flunk("Ops.KitSurface.check_kit/1 is not defined")
  end

  defp entry?(row, {:fun, name, arity}),
    do: match?({_module, ^name, ^arity}, row.entry)

  defp entry?(row, {:use, suffix}),
    do: match?({:use, _}, row.entry) and inspect(elem(row.entry, 1)) =~ ~r/\.#{suffix}$/

  defp entry?(row, {:tag, tag}), do: row.entry == {:tag, tag}

  defp fake_kit(tmp, rows, modules) do
    root = Path.join(tmp, "kit")

    write(root, "lib/lagrange_test_kit.ex", """
    defmodule LagrangeTestKit do
      @moduledoc "A kit."
      @surface #{inspect(rows, limit: :infinity)}
      @doc "The surface."
      def surface, do: @surface
    end
    """)

    Enum.each(modules, fn {rel, body} -> write(root, rel, body) end)
    root
  end

  @thing """
  defmodule LagrangeTestKit.Thing do
    @moduledoc "Things."

    @doc "Documented."
    def documented(x), do: x

    def undocumented(x), do: x

    @doc "Without an example."
    def unexampled(x), do: x

    @doc "Waits."
    defmacro assert_event(event, pattern \\\\ nil, timeout \\\\ 100), do: {event, pattern, timeout}
  end
  """

  @rows [
    %{
      entry: {LagrangeTestKit.Thing, :documented, 1},
      practice: "wait-on-events",
      replaces: [:sleep],
      example: "test/examples/documented_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Thing, :undocumented, 1},
      practice: "wait-on-events",
      replaces: [:polls],
      example: "test/examples/undocumented_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Thing, :unexampled, 1},
      practice: "wait-on-events",
      replaces: [:polls],
      example: "test/examples/missing_test.exs"
    },
    %{
      entry: {LagrangeTestKit.Thing, :assert_event, 2},
      practice: "wait-on-events",
      replaces: [:polls],
      example: "test/examples/documented_test.exs"
    }
  ]

  defp examples(root) do
    write(root, "test/examples/documented_test.exs", "")
    write(root, "test/examples/undocumented_test.exs", "")
    root
  end

  describe "the surface lists each entry with its practice and example" do
    @describetag subject: "Ops.KitSurface"

    test "every required entry is there with an anchor, its replaced rules and a real example" do
      rows = surface()

      for wanted <- [
            {:use, "DataCase"},
            {:use, "ConnCase"},
            {:fun, :with_config, 2},
            {:fun, :with_env, 1},
            {:fun, :freeze, 1},
            {:fun, :advance, 1},
            {:fun, :assert_event, 2},
            {:fun, :refute_event, 2},
            {:fun, :stub_port, 2},
            {:fun, :expect_port, 3},
            {:fun, :seed!, 2},
            {:tag, :quarantine},
            {:fun, :start, 1}
          ] do
        assert Enum.any?(rows, &entry?(&1, wanted)), "no surface entry for #{inspect(wanted)}"
      end

      practices = File.read!(@practices)

      for row <- rows do
        assert is_binary(row.practice) and row.practice != "", inspect(row.entry)

        assert practices =~ "{##{row.practice}}",
               "#{inspect(row.entry)}: no anchor {##{row.practice}} in testing-practices.md"

        assert is_list(row.replaces) and row.replaces != [] and
                 Enum.all?(row.replaces, &is_atom/1),
               inspect(row.entry)

        assert File.regular?(Path.join(@kit, row.example)),
               "#{inspect(row.entry)}: #{row.example} does not exist"
      end
    end

    @tag subject: "Ops.KitSurface/real-kit-passes-own-check"
    test "the real kit passes its own check" do
      assert kit(root: @root, added: []) == []
    end
  end

  describe "an undocumented entry fails" do
    @describetag subject: "Ops.KitSurface"

    test "the step names the entry without a doc and the one without an example", %{tmp_dir: tmp} do
      root = examples(fake_kit(tmp, @rows, [{"lib/lagrange_test_kit/thing.ex", @thing}]))
      opts = [root: tmp, kit: root, hygiene: nil, practices: nil, added: []]
      findings = kit(opts)
      messages = Enum.map(findings, & &1.message)

      assert Enum.any?(messages, &(&1 =~ "undocumented/1" and &1 =~ "no doc")), inspect(messages)

      assert Enum.any?(messages, &(&1 =~ "unexampled/1" and &1 =~ "no example")),
             inspect(messages)

      refute Enum.any?(messages, &(&1 =~ "documented/1" and not (&1 =~ "undocumented"))),
             inspect(messages)

      refute Enum.any?(messages, &(&1 =~ "assert_event")), inspect(messages)

      error = assert_raise Mix.Error, fn -> check_kit!(opts) end
      assert error.message =~ "undocumented/1"
      assert error.message =~ "unexampled/1"
    end
  end

  describe "every hygiene rule points at the kit" do
    @describetag subject: "Ops.KitSurface"

    test "a rule whose replacement names a function off the surface fails", %{tmp_dir: tmp} do
      rows = Enum.reject(@rows, &(elem(&1.entry, 1) in [:undocumented, :unexampled]))
      root = examples(fake_kit(tmp, rows, [{"lib/lagrange_test_kit/thing.ex", @thing}]))

      write(tmp, "hygiene.ex", ~S"""
      defmodule LagrangeGen.TestHygiene do
        @rows [
          %{name: :polls, match: ~r/Process.nap/, trees: [:apps], instead: "assert_event/2", anchor: "wait-on-events", since: nil},
          %{name: :retry, match: ~r/retry/, trees: [:apps], instead: "Eventually.value!/3", anchor: "wait-on-events", since: nil}
        ]
        def rows, do: @rows
      end
      """)

      opts = [
        root: tmp,
        kit: root,
        hygiene: Path.join(tmp, "hygiene.ex"),
        practices: nil,
        added: []
      ]

      messages = Enum.map(kit(opts), & &1.message)

      assert Enum.any?(messages, &(&1 =~ "retry" and &1 =~ "Eventually.value!/3")),
             inspect(messages)

      refute Enum.any?(messages, &(&1 =~ "polls")), inspect(messages)
      assert_raise Mix.Error, ~r/Eventually\.value!\/3/, fn -> check_kit!(opts) end
    end
  end

  describe "an off-surface kit call in a product test is reported" do
    @describetag subject: "Ops.KitSurface"

    test "the step names the file, the line and the entry to use", %{tmp_dir: tmp} do
      rows = Enum.reject(@rows, &(elem(&1.entry, 1) in [:undocumented, :unexampled]))
      root = examples(fake_kit(tmp, rows, [{"lib/lagrange_test_kit/thing.ex", @thing}]))
      file = "apps/axonn/test/axonn/some_test.exs"

      added = [
        {file, 12, "    LagrangeTestKit.Owner.open(self(), \"x\")"},
        {file, 13, "    LagrangeTestKit.Thing.documented(1)"},
        {file, 14, "    documented(1)"}
      ]

      opts = [root: tmp, kit: root, hygiene: nil, practices: nil, added: added]
      findings = kit(opts)

      assert [finding] = Enum.filter(findings, &(&1.file == file)), inspect(findings)
      assert finding.line == 12
      assert finding.message =~ "LagrangeTestKit.Owner"
      assert finding.message =~ ~r/LagrangeTestKit\.Thing\.(documented\/1|assert_event\/2)/
      assert_raise Mix.Error, ~r/some_test\.exs:12/, fn -> check_kit!(opts) end
    end
  end
end
