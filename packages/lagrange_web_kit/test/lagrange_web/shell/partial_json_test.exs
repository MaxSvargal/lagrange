defmodule LagrangeWeb.Shell.PartialJsonTest do
  @moduledoc """
  `studio/FR-016` — the completer's table of outcomes.

  ## Why the assertions are on decoded terms and not on repaired text

  The repaired text is an implementation detail: `{"a": "b"}` and `{"a":"b"}`
  are the same answer, and a test that pinned the bytes would fail on a
  whitespace change that no reader could see. What `FR-016` is about is what
  the reader ends up looking at, and that is the term `Jason` returns. So every
  case here asserts the *decoded* value, which also proves the thing the design
  delegates for: the repair produces text `Jason` accepts.
  """
  use ExUnit.Case, async: true

  alias LagrangeWeb.Shell.PartialJson

  # The ten fragments of design D1's table, in its order. Each is a real prefix
  # shape: the first three are the opening bytes of any role reply, the rest are
  # taken from Designer and Clarifier replies.
  describe "design D1's table" do
    @tag subject: "LagrangeWeb.Shell.PartialJson/alone-empty-object"
    test "`{` alone is an empty object" do
      assert decode("{") == %{}
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/key-only-started-not-field"
    test "a key that has only started is not a field" do
      assert decode(~s({"su)) == %{}
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/key-colon-no-value-yet"
    test "a key with a colon and no value yet is not a field" do
      assert decode(~s({"summary": )) == %{}
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/value-string-only-started-kept"
    test "a value string that has only started is kept and closed" do
      assert decode(~s({"summary": "A single-view todo app for ca)) ==
               %{"summary" => "A single-view todo app for ca"}
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/partial-value-inside-nested-object"
    test "a partial value inside a nested object inside a list is kept" do
      assert decode(~s({"summary": "done", "surfaces": [{"name": "Task li)) ==
               %{"summary" => "done", "surfaces" => [%{"name" => "Task li"}]}
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/escaped-quote-not-mistaken-closing"
    test "an escaped quote is not mistaken for the closing quote" do
      assert decode(~S({"summary": "esc \" inside)) == %{"summary" => ~s(esc " inside)}
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/trailing-comma-cut-back-last"
    test "a trailing comma is cut back to the last settled member" do
      assert decode(~s({"summary": "done", )) == %{"summary" => "done"}
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/partial-value-string-keeps-only"
    test "a partial value string keeps only the text, not the punctuation around it" do
      assert decode(~s({"a": [1, 2, )) == %{"a" => [1, 2]}
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/three-levels-container-closed-behind"
    test "three levels of container are closed behind a partial value" do
      assert decode(~s({"a": {"b": {"c": "deep par)) ==
               %{"a" => %{"b" => %{"c" => "deep par"}}}
    end
  end

  # ⚠️ Its own test, because it is the one case where "keep the prefix" would be
  # actively wrong rather than merely early: `12` is not a prefix of `125`, it is
  # a different number, and showing it would put a value on the transcript that
  # the reply never said.
  @tag criterion: "studio/FR-016/S6"
  @tag subject: "LagrangeWeb.Shell.PartialJson/incomplete-number-cut-not-kept"
  test "an incomplete number is cut, not kept" do
    assert decode(~s({"summary": "done", "count": 12)) == %{"summary" => "done"}

    # And the settled number survives, so the cut is about incompleteness and
    # not about numbers.
    assert decode(~s({"summary": "done", "count": 125})) ==
             %{"summary" => "done", "count" => 125}
  end

  describe "nothing readable yet" do
    @tag subject: "LagrangeWeb.Shell.PartialJson/empty-prefix-no-reply"
    test "an empty prefix has no reply in it" do
      assert PartialJson.complete("") == :error
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/whitespace-alone-no-reply"
    test "whitespace alone has no reply in it" do
      assert PartialJson.complete("   \n  ") == :error
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/non-binary-not-prefix"
    test "a non-binary is not a prefix" do
      assert PartialJson.complete(nil) == :error
    end
  end

  @tag subject: "LagrangeWeb.Shell.PartialJson/settled-reply-survives-completer-unchanged"
  test "a settled reply survives the completer unchanged" do
    settled = ~s({"summary": "done", "surfaces": [{"name": "List", "elements": ["a", "b"]}]})

    assert decode(settled) == Jason.decode!(settled)
  end

  # ⚠️ Every byte prefix, not a sampled few. The producer
  # (`Lagrange.Engine.Roles.Model.Prose`) flushes on a byte count and a timer, so
  # the cut points are wherever the model happened to be when 512 bytes or
  # 200ms elapsed -- which is to say, anywhere. A test that checked ten chunk
  # boundaries would be testing ten arbitrary offsets and calling it coverage.
  #
  # The contract is deliberately weak -- readable *or* `:error` -- because
  # `:error` is a correct answer for an early prefix. What it forbids is the
  # only thing a renderer cannot survive: `complete/1` returning text `Jason`
  # then refuses, raising, or not coming back.
  describe "every prefix of a real reply" do
    setup do
      %{reply: String.trim(File.read!(fixture_path()))}
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/either-readable-honestly-unreadable"
    test "is either readable or honestly unreadable", %{reply: reply} do
      for length <- 0..byte_size(reply) do
        prefix = binary_part(reply, 0, length)

        case PartialJson.complete(prefix) do
          {:ok, repaired} ->
            assert {:ok, _term} = Jason.decode(repaired),
                   """
                   The #{length}-byte prefix repaired to text Jason refuses.

                     prefix:   #{inspect(prefix, limit: :infinity)}
                     repaired: #{inspect(repaired, limit: :infinity)}
                   """

          :error ->
            :ok
        end
      end
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/never-says-anything-settled-reply"
    test "never says anything the settled reply does not", %{reply: reply} do
      settled = Jason.decode!(reply)

      for length <- 0..byte_size(reply) do
        with {:ok, repaired} <- PartialJson.complete(binary_part(reply, 0, length)),
             {:ok, term} <- Jason.decode(repaired) do
          assert covered_by?(term, settled),
                 """
                 The #{length}-byte prefix decodes to something the finished reply
                 does not contain:

                   #{inspect(term, limit: :infinity)}
                 """
        end
      end
    end

    # Every field of `partial` is present in `settled`, every string is a
    # prefix of the settled one, every list a prefix of the settled list. This
    # is what "an early view of the reply" means, stated as a relation.
    defp covered_by?(partial, settled) when is_map(partial) and is_map(settled) do
      Enum.all?(partial, fn {key, value} ->
        Map.has_key?(settled, key) and covered_by?(value, Map.fetch!(settled, key))
      end)
    end

    defp covered_by?(partial, settled) when is_list(partial) and is_list(settled) do
      length(partial) <= length(settled) and
        partial |> Enum.zip(settled) |> Enum.all?(fn {p, s} -> covered_by?(p, s) end)
    end

    defp covered_by?(partial, settled) when is_binary(partial) and is_binary(settled),
      do: String.starts_with?(settled, partial)

    defp covered_by?(partial, settled), do: partial == settled
  end

  # ⚠️ A prefix can land mid-codepoint. `Prose` appends whole deltas so its own
  # flushes do not, but this suite cuts at every byte and a future producer that
  # sliced its buffer would too -- and the answer must still be text, not a
  # crash.
  @tag subject: "LagrangeWeb.Shell.PartialJson/prefix-cut-inside-multi-byte"
  test "a prefix cut inside a multi-byte codepoint is still readable" do
    reply = ~s({"summary": "réponse — dône"})

    for length <- 0..byte_size(reply) do
      case PartialJson.complete(binary_part(reply, 0, length)) do
        {:ok, repaired} -> assert {:ok, _term} = Jason.decode(repaired)
        :error -> :ok
      end
    end
  end

  # `studio/FR-016/S6` -- design D2. A model that fences its reply despite being
  # told not to must read the same as one that did not; the fence is transport,
  # and `S6` says transport is never the reading.
  #
  # ⚠️ The mid-stream shape is an *unterminated* fence: the closing ``` has not
  # been written yet and will not be until the last chunk. A fence rule that
  # only recognised a matched pair would leave every fenced reply unreadable for
  # its entire life and readable only at the instant it settled -- which is the
  # bug this change exists to remove.
  describe "a fenced reply" do
    @bare ~s({"summary": "done", "surfaces": [{"name": "List"}]})

    @tag subject: "LagrangeWeb.Shell.PartialJson/reads-same-bare-once-settled"
    test "reads the same as the bare one once settled" do
      assert decode("```json\n" <> @bare <> "\n```") == decode(@bare)
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/reads-same-behind-fence-no"
    test "reads the same behind a fence with no language" do
      assert decode("```\n" <> @bare <> "\n```") == decode(@bare)
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/reads-same-while-closing-fence"
    test "reads the same while the closing fence is still missing" do
      assert decode("```json\n" <> @bare) == decode(@bare)
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/opening-fence-nothing-after-no"
    test "an opening fence with nothing after it has no reply in it" do
      assert PartialJson.complete("```") == :error
      assert PartialJson.complete("```js") == :error
      assert PartialJson.complete("```json\n") == :error
    end

    @tag subject: "LagrangeWeb.Shell.PartialJson/prefix-fenced-reply-reads-prefix"
    test "every prefix of the fenced reply reads as a prefix of the bare one" do
      fenced = "```json\n" <> @bare <> "\n```"

      for length <- 0..byte_size(fenced) do
        case PartialJson.complete(binary_part(fenced, 0, length)) do
          {:ok, repaired} ->
            assert {:ok, term} = Jason.decode(repaired)
            assert covered_by?(term, Jason.decode!(@bare))

          :error ->
            :ok
        end
      end
    end
  end

  defp fixture_path do
    Path.expand("../../support/fixtures/designer_reply.json", __DIR__)
  end

  defp decode(prefix) do
    assert {:ok, repaired} = PartialJson.complete(prefix),
           "#{inspect(prefix)} produced nothing readable"

    assert {:ok, term} = Jason.decode(repaired),
           "#{inspect(prefix)} repaired to #{inspect(repaired)}, which Jason refused"

    term
  end
end
