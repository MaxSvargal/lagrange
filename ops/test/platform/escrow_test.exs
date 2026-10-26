defmodule Axonn.Platform.EscrowTest do
  @moduledoc "`deployment/FR-016/S3`: the escrow in the repository holds no plaintext value."
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)

  @encrypted """
  secrets:
      SECRET_KEY_BASE: ENC[AES256_GCM,data:abc,iv:def,tag:ghi,type:str]
      EXA_API_KEY: ENC[AES256_GCM,data:jkl,iv:mno,tag:pqr,type:str]
  digests:
      SECRET_KEY_BASE: 5e884898da28047151d0e56f8dc6292773603d0d6aabbdd62a11ef721d1542d8
  sops:
      mac: ENC[AES256_GCM,data:x,iv:y,tag:z,type:str]
  """

  @tag scenario: "deployment/FR-016/S3"
  test "every tracked escrow value is ciphertext" do
    assert Ops.Escrow.plaintext(@root) == []
  end

  @tag scenario: "deployment/FR-016/S3"
  test "an encrypted file passes, and its readable digests are not secrets" do
    assert Ops.Escrow.plaintext_in(@encrypted, "ops/secrets/platform.sops.yaml") == []
  end

  @tag scenario: "deployment/FR-016/S3"
  test "a plaintext value names the file and the key" do
    text = String.replace(@encrypted, ~r/EXA_API_KEY: ENC\[[^\]]*\]/, "EXA_API_KEY: sk-live-123")

    assert Ops.Escrow.plaintext_in(text, "ops/secrets/platform.sops.yaml") ==
             [{"ops/secrets/platform.sops.yaml", "EXA_API_KEY"}]
  end

  @tag scenario: "deployment/FR-016/S3"
  test "a quoted plaintext value is found, and the last key is not skipped" do
    text = "secrets:\n    A: ENC[x]\n    B: \"plain\"\n"
    assert Ops.Escrow.plaintext_in(text, "f") == [{"f", "B"}]
  end
end
