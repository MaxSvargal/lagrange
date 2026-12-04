defmodule Lagrange.Hosting.ImageUserTest do
  @moduledoc """
  The refusal a uid disagreement earns.

  ## Why this grades `agree/3` rather than `check/1`

  `check/1` asks the host a question, and on macOS -- where Docker Desktop
  remaps ownership across the bind mount -- the honest answer is always `:ok`.
  So every assertion about the refusal itself would be unreachable on the
  machine most of this repository's development happens on, which is the same
  as not having one. `agree/3` is the decision with the facts already gathered,
  and it is gradeable anywhere.

  `Lagrange.Hosting.WorkspaceOwnershipTest` is the other half: that the numbers
  `check/1` gathers are the right numbers, on a host where they mean something.

  ## What the refusal has to carry

  Both uids and the remedy, because the person who can act on this is an
  operator reading a provisioning failure. `{:error, :uid_mismatch}` would name
  the class and leave them to find the two numbers themselves -- and the whole
  argument for refusing at provision time rather than at the first merge is that
  the refusal reaches somebody who can fix it.

  ## Fault injection

  MEASURED 2026-09-09, applied and reverted: `agree/3`'s refusal message
  interpolated `image_uid` in both positions. Red on "names both uids", which
  found it by asserting the platform's number is in the sentence -- the mutant
  a message asserted only by `=~ "uid"` would keep.
  """
  use ExUnit.Case, async: true
  # guards: 4ddd5525a, the sandbox container writes files the platform cannot commit

  alias Lagrange.Hosting.ImageUser

  describe "agree/3" do
    @tag subject: "Lagrange.Hosting.ImageUser/agreeing-uids-provision"
    test "agreeing uids provision" do
      assert ImageUser.agree("lagrange-sandbox-fullstack:abc", 1000, 1000) == :ok
      assert ImageUser.agree("lagrange-sandbox-fullstack:abc", 0, 0) == :ok
    end

    @tag subject: "Lagrange.Hosting.ImageUser/disagreement-refused-refusal-names-both-uids"
    test "a disagreement is refused, and the refusal names both uids" do
      assert {:error, {:sandbox_image_uid_mismatch, message}} =
               ImageUser.agree("lagrange-sandbox-fullstack:abc", 0, 501)

      assert message =~ "lagrange-sandbox-fullstack:abc"
      assert message =~ "uid 0"
      assert message =~ "uid 501"
    end

    @tag subject: "Lagrange.Hosting.ImageUser/refusal-names-remedy-operator-can-carry-out"
    test "the refusal names a remedy the operator can carry out" do
      assert {:error, {:sandbox_image_uid_mismatch, message}} =
               ImageUser.agree("lagrange-sandbox-fullstack:abc", 1000, 501)

      assert message =~ "docker/Dockerfile.sandbox-fullstack"
      assert message =~ "rebuild"
    end
  end

  describe "check/1" do
    @tag subject: "Lagrange.Hosting.ImageUser/image-nothing-names-disagreement"
    test "an image nothing names is not a disagreement" do
      assert ImageUser.check(nil) == :ok
    end

    # ⚠️ Not "the image is fine": an image tag no daemon has is unanswerable,
    # and an unanswerable question is answered `:ok` deliberately. The missing
    # image is the mechanism's failure to report a moment later, with the pull
    # in it; restating it here as a uid problem would name the wrong cause.
    @tag subject: "Lagrange.Hosting.ImageUser/image-host-cannot-inspect-disagreement-either"
    test "an image this host cannot inspect is not a disagreement either" do
      assert ImageUser.check("acme-nonexistent:#{System.unique_integer([:positive])}") == :ok
    end
  end

  describe "container_user/1" do
    @tag subject: "Lagrange.Hosting.ImageUser/no-image-keeps-its-own-user"
    test "no image, or one this host cannot inspect, keeps the image's own user" do
      assert ImageUser.container_user(nil) == nil

      assert ImageUser.container_user("acme-nonexistent:#{System.unique_integer([:positive])}") ==
               nil
    end
  end
end
