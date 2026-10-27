defmodule Lagrange.Engine.Roles.ReplyTest do
  @moduledoc """
  What `Lagrange.Engine.Roles.Reply.decode/1` accepts as a reply to "JSON only".

  MEASURED 2026-09-22, project `01a0c82c-9665`: the Planner explored the
  checkout with tools, then ended its turn on a sentence of findings, a blank
  line, and a complete, well-formed plan object. The decode read from byte 0,
  refused with `%Jason.DecodeError{position: 0}`, and the run stopped during
  planning -- over a plan the model had written in full.
  """

  use ExUnit.Case, async: true
  # guards: 4cdb2e5b9, a JSON reply after a paragraph of prose is refused and stops the run

  alias Lagrange.Engine.Roles.Reply

  @plan ~s({"summary": "The database gets stood up.", "steps": [{"id": "s1", "summary": "Create the tables", "rationale": "no migrations {yet}"}]})

  @tag subject: "Lagrange.Engine.Roles.Reply#bare"
  test "a bare object decodes" do
    assert {:ok, %{"steps" => [_]}} = Reply.decode(@plan)
  end

  @tag subject: "Lagrange.Engine.Roles.Reply#fenced"
  test "a fenced object decodes" do
    assert {:ok, %{"steps" => [_]}} = Reply.decode("```json\n#{@plan}\n```")
  end

  @tag subject: "Lagrange.Engine.Roles.Reply#after_prose"
  test "an object after a paragraph of findings decodes (the measured reply)" do
    text =
      "Confirmed: no migrations exist yet, but the app code, forms (reservation " <>
        "dialog, subscriber footer form), and seed content are fully built.\n\n" <> @plan

    assert {:ok, %{"summary" => "The database gets stood up.", "steps" => [step]}} =
             Reply.decode(text)

    assert step["rationale"] == "no migrations {yet}"
  end

  @tag subject: "Lagrange.Engine.Roles.Reply#between_prose"
  test "an object between prose and a fence, with prose after it, decodes" do
    text = "Here is the plan:\n\n```json\n#{@plan}\n```\n\nLet me know if {anything} changes."

    assert {:ok, %{"steps" => [_]}} = Reply.decode(text)
  end

  @tag subject: "Lagrange.Engine.Roles.Reply#pretty"
  test "a pretty-printed object after prose decodes" do
    pretty = @plan |> Jason.decode!() |> Jason.encode!(pretty: true)

    assert {:ok, %{"steps" => [_]}} = Reply.decode("I read the code first.\n" <> pretty)
  end

  @tag subject: "Lagrange.Engine.Roles.Reply#cut_short"
  test "an object cut short after prose is still refused, not closed for it" do
    text = "Findings first.\n\n" <> String.slice(@plan, 0..-2//1)

    assert {:error, %Jason.DecodeError{position: 0}} = Reply.decode(text)
  end

  @tag subject: "Lagrange.Engine.Roles.Reply#no_object"
  test "prose with no object is refused with the original decode error" do
    assert {:error, %Jason.DecodeError{position: 0}} = Reply.decode("I could not plan this.")
  end

  @tag subject: "Lagrange.Engine.Roles.Reply#not_object"
  test "valid JSON that is not an object is still refused as such" do
    assert {:error, {:not_a_json_object, [1, 2]}} = Reply.decode("[1, 2]")
  end
end
