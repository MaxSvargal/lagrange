defmodule Lagrange.Engine.Prompt.FragmentVersionTest do
  @moduledoc """
  A fragment is versioned like any prompt subject (`agents/FR-294`): a version published for `fragment.reask` and pinned by a profile
  layer is the text the registry renders, and the shipped text without one.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Prompt.Fragment
  alias Lagrange.Engine.Prompt.Subject
  alias Lagrange.Operators

  @tag subject: "Lagrange.Engine/pinned-fragment-version-text-rendered"
  test "a pinned fragment version is the text rendered; no pin is the shipped one" do
    op =
      Operators.grant_agent_configuration!(
        Operators.create_operator!("op-#{System.unique_integer([:positive])}@example.com",
          authorize?: false
        ),
        authorize?: false
      )

    assert {:ok, %{identity?: false, calls: %{"text" => _}}} =
             Subject.declaration("fragment.reask")

    shipped = Subject.shipped("fragment.reask")

    assert Fragment.render("fragment.reask", "text", %{}, Loader.context(nil, nil)) ==
             shipped.methods["text"]

    version =
      Engine.publish_prompt_version!(
        %{
          subject: "fragment.reask",
          identity: nil,
          methods: %{"text" => "Send the JSON object again."},
          note: "shorter"
        },
        actor: op
      )

    Engine.publish_profile_layer!(
      %{
        subject: "fragment.reask",
        scope_kind: :global,
        settings: %{"prompt" => version.version},
        note: "pin"
      },
      actor: op
    )

    assert Fragment.render("fragment.reask", "text", %{}, Loader.context(nil, nil)) ==
             "Send the JSON object again."
  end
end
