defmodule Lagrange.DeliverablesTest.Hooks do
  @moduledoc false
  def video(_run, _stage), do: {:ok, %{}}
end

defmodule Lagrange.DeliverablesTest.Declared do
  @moduledoc false
  use Lagrange.Deliverables

  deliverables do
    flow :ad do
      deliver(:video, name: "{product}-{format}")
      deliver(:cover, name: "{product}-cover")
    end
  end
end

defmodule Lagrange.DeliverablesTest do
  @moduledoc "`agents/FR-489`: a product's deliverables declaration, its names and its compile-time checks."
  use ExUnit.Case, async: true

  alias Lagrange.Deliverables
  alias Lagrange.Deliverables.Naming
  alias Lagrange.DeliverablesTest.Declared

  defp flow! do
    name = "Lagrange.DeliverablesTest.Flow#{System.unique_integer([:positive])}"

    [{module, _}] =
      Code.compile_string("""
      defmodule #{name} do
        use Lagrange.Engine.Flow

        start_form do
          input(:product, :string, label: "Product")
        end

        artifacts do
          artifact :video do
            label "Video"
            stored :inline
            extract {Lagrange.DeliverablesTest.Hooks, :video}
          end
        end

        pipeline do
          stage :solo do
            produces [:video]
            next :complete
          end
        end
      end
      """)

    module
  end

  defp declare(body) do
    name = "Lagrange.DeliverablesTest.Probe#{System.unique_integer([:positive])}"

    [{module, _}] =
      Code.compile_string("""
      defmodule #{name} do
        use Lagrange.Deliverables

        deliverables do
          #{body}
        end
      end
      """)

    module
  end

  @tag subject: "Lagrange.Deliverables.Dsl/deliverables-keep-declaration-order"
  test "deliverables/0 keeps its shape: each flow's types and patterns in declaration order" do
    assert Declared.deliverables() == %{
             ad: [
               %{type: :video, name: "{product}-{format}"},
               %{type: :cover, name: "{product}-cover"}
             ]
           }
  end

  @tag scenario: "agents/FR-489/S1"
  test "names are built from the run's inputs" do
    [%{name: pattern} | _] = Declared.deliverables().ad

    names =
      for format <- ~w(wb ozon),
          do:
            Naming.name(
              pattern,
              %{
                "product" => "\u{0427}\u{0430}\u{0439}\u{043D}\u{0438}\u{043A}",
                "format" => format
              },
              "mp4"
            )

    assert names == [
             "\u{0427}\u{0430}\u{0439}\u{043D}\u{0438}\u{043A}-wb.mp4",
             "\u{0427}\u{0430}\u{0439}\u{043D}\u{0438}\u{043A}-ozon.mp4"
           ]
  end

  @tag scenario: "agents/FR-489/S2"
  test "the second of two equal names is suffixed before its extension" do
    assert Naming.unique([{1, "a.mp4"}, {2, "a.mp4"}, {3, "a.mp4"}], ["b.mp4"]) ==
             [{1, "a.mp4"}, {2, "a-2.mp4"}, {3, "a-3.mp4"}]
  end

  @tag subject: "Lagrange.Deliverables.Naming.name/3"
  test "a name has no separator or control character and is cut to 120 bytes before its extension" do
    name = Naming.name("{x}", %{"x" => "../a\n/" <> String.duplicate("\u{044F}", 100)}, "png")

    refute name =~ ~r{[/\\[:cntrl:]]}u
    assert byte_size(Path.rootname(name)) <= 120
    assert String.valid?(name) and String.ends_with?(name, ".png")
  end

  @tag subject: "Lagrange.Deliverables.verify!/3"
  test "a type the flow never produces, or an unknown placeholder, fails verification" do
    declared = Declared.deliverables()

    assert :ok =
             Deliverables.verify!(declared, %{ad: [:video, :cover]}, %{ad: ["product", "format"]})

    assert_raise ArgumentError, ~r/never produces/, fn ->
      Deliverables.verify!(declared, %{ad: [:video]}, %{ad: ["product", "format"]})
    end

    assert_raise ArgumentError, ~r/format/, fn ->
      Deliverables.verify!(declared, %{ad: [:video, :cover]}, %{ad: ["product"]})
    end
  end

  @tag subject: "Lagrange.Deliverables.Transformers.Check"
  test "a flow module's declaration compiles when its types and placeholders resolve" do
    flow = inspect(flow!())

    module = declare("flow #{flow} do\n deliver(:video, name: \"{product}-{index}\")\n end")

    assert %{^flow => [%{type: :video}]} =
             Map.new(module.deliverables(), fn {name, delivers} -> {inspect(name), delivers} end)
  end

  @tag subject: "Lagrange.Deliverables.Transformers.Check/unknown-placeholder-fails"
  test "an unknown placeholder fails compilation, naming it" do
    flow = inspect(flow!())

    assert_raise Spark.Error.DslError, ~r/\{colour\}/, fn ->
      declare("flow #{flow} do\n deliver(:video, name: \"{product}-{colour}\")\n end")
    end
  end

  @tag subject: "Lagrange.Deliverables.Transformers.Check/unproduced-type-fails"
  test "a type the flow never produces fails compilation, naming it" do
    flow = inspect(flow!())

    assert_raise Spark.Error.DslError, ~r/never produces the deliverable :cover/, fn ->
      declare("flow #{flow} do\n deliver(:cover, name: \"{product}\")\n end")
    end
  end

  @tag subject: "Lagrange.Deliverables.Dsl"
  test "a deliverable declared twice in one flow fails compilation" do
    assert_raise Spark.Error.DslError, ~r/video/, fn ->
      declare("""
      flow :ad do
        deliver(:video, name: "{product}")
        deliver(:video, name: "{product}-again")
      end
      """)
    end
  end

  @tag subject: "Lagrange.Deliverables.Dsl/flow-declared-twice-fails"
  test "a flow declared twice fails compilation" do
    assert_raise Spark.Error.DslError, ~r/ad/, fn ->
      declare("""
      flow :ad do
        deliver(:video, name: "{product}")
      end

      flow :ad do
        deliver(:cover, name: "{product}")
      end
      """)
    end
  end
end
