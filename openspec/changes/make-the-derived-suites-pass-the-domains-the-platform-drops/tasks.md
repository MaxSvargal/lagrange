Each domain task has the same shape. Take the domain out of `except:` in the package's
`config/test.exs` and run the package's derived suites: that run is the red test. Give each red
example a kit generator or input fix, or a `domain_skip:` or `matrix_skip:` row with its reason
(the rows of `packages/lagrange_model_access/config/test.exs` are the form). Then add the keys to
`test/derived.lock` with `MIX_ENV=test mix lagrange.examples.write`, never by hand. A fix in the kit gets its
own test in `packages/lagrange_resource/test/lagrange/examples/`. A cell that shows a policy
defect is not skipped: it becomes its own change, named in the hand-back. What a derived example
expects does not change here, since that needs a delta of `verification`.

Not repeated here: parent-keyed reads and `match:` patterns
(`build-derived-examples-for-parent-reads-and-patterns`), and the verdict on
`Connection.connections` and `SignalReceipt.prune_expired`
(`settle-the-two-access-cells-the-matrix-flagged`).

## 1. Kernel

- [ ] 1.1 Return `Lagrange.Webhooks` to the mount in `packages/lagrange_kernel/config/test.exs`. Its stated cause, no generator for an encrypted secret, was fixed for `AshSandbox.EncryptedSecret` in `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generator.ex` (`@underlying`); add `Lagrange.Resource.Secrets.Encrypted` there if the run still asks for it, with its test first in `packages/lagrange_resource/test/lagrange/examples/derived_inputs_test.exs`. {tier: standard} {tokens: 40000}
  Fault-injection plan: packages/lagrange_kernel/lib/lagrange/webhooks/endpoint.ex -- one policy is removed: a derived access example fails naming the endpoint
  Oracle: a mount that still drops the domain runs no key starting with `Lagrange.Webhooks.`, so `test/derived.lock` gains none.
  Verify: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test --only derived`
- [ ] 1.2 Return `Lagrange.Metering` and `Lagrange.Outbox` to the mount the same way. `SignalReceipt.prune_expired` takes the `matrix_skip:` row with the reason `settle-the-two-access-cells-the-matrix-flagged` found; if that change is still open, take its task 1.2 first. {after: 1.1} {tier: standard} {tokens: 40000}
  Fault-injection plan: packages/lagrange_kernel/config/test.exs -- `Lagrange.Outbox` is put back into `except:`: the lock test fails on the keys that vanished
  Oracle: a `domain_skip:` row for a whole resource passes the run and shows as that resource's missing keys in the lock's diff.
  Verify: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test --only derived`
- [ ] 1.3 Return `Lagrange.Integrations` and `Lagrange.Operators` to the mount the same way. `Connection.connections` takes the verdict of `settle-the-two-access-cells-the-matrix-flagged` task 1.1. {after: 1.2} {tier: standard} {tokens: 45000}
  Fault-injection plan: packages/lagrange_kernel/config/test.exs -- `Lagrange.Integrations` is put back into `except:`: the lock test fails on the keys that vanished
  Oracle: a skip row that names the isolation example of a tenant-owned read hides the case the matrix found; the row must name the test that covers it.
  Verify: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test --only derived`
- [ ] 1.4 Return `Lagrange.Accounts` to the mount. Its sign-in strategy, token and confirmation actions need a password, a `jti` or a token that a drawn input cannot match: give each such action a `domain_skip:` row naming the hand test that runs it, and keep every other action of the domain derived. Then remove `domains:` and its `reason:` from the config, as nothing is dropped any more. {after: 1.3} {tier: standard} {tokens: 45000}
  Fault-injection plan: packages/lagrange_kernel/config/test.exs -- the `domain_skip:` row of `sign_in_with_password` is removed: the derived run fails naming that action
  Oracle: a row whose named hand test does not exist passes the run; check each path with `git ls-files`.
  Verify: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test --only derived`

## 2. Storage

- [ ] 2.1 Return `Lagrange.Assets` to the mount in `packages/lagrange_storage/config/test.exs`. The generated actor has no standing in the generated tenant there, as it had none in hosting: name a product module whose member owns its rows, modelled on `packages/lagrange_hosting/test/support/examples_product.ex`, in `product:` of the config. The actions that need an uploaded object keep a `domain_skip:` row. {tier: standard} {tokens: 45000}
  Fault-injection plan: packages/lagrange_storage/lib/lagrange/assets/asset.ex -- the owner check of one `reserve` action is removed: a derived access example fails naming it
  Oracle: a member that is a platform admin passes every allowed cell and fails the refusal cells.
  Verify: `cd packages/lagrange_storage && MIX_DEPS_PATH="$PWD/../../deps" mix test --only derived`

## 3. Engine

- [ ] 3.1 Return `Lagrange.Engine` to the mount in `packages/lagrange_engine/config/test.exs`, with a product module whose member has standing in the tenant, as in 2.1. Confirm the report that `ClientError.report` is allowed to another tenant's actor: when the call can write into another tenant, stop and hand it back as a tenant isolation defect; when it is meant, its `matrix_skip:` row says why. Skip rows only for the `Run` and `Thread` actions that need a running flow. {after: 2.1} {tier: standard} {tokens: 60000}
  Fault-injection plan: packages/lagrange_engine/config/test.exs -- the product module is replaced by the platform's default: the `Thread.open` example fails as forbidden
  Oracle: rows that skip every `Thread` and `Run` action pass the run and leave no `Thread` key in the lock.
  Verify: `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test --only derived`

## 4. Hosting

- [ ] 4.1 Return `Lagrange.Hosting.Routing` to the mount in `packages/lagrange_hosting/config/test.exs`: set `Lagrange.Hosting.Routing.Targets` an `implementation:` for the suite and name `Lagrange.Hosting.Test.ExamplesProduct` in `product:`. {tier: standard} {tokens: 45000}
  Fault-injection plan: packages/lagrange_hosting/config/test.exs -- the `implementation:` is removed: the `CrawlerFile.put` example fails on the missing port
  Oracle: a `domain_skip:` of `put` and `capture` passes the run without the port and leaves both keys out of the lock.
  Verify: `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test --only derived`
- [ ] 4.2 Return `Lagrange.Hosting` to the mount. The hand suite `packages/lagrange_hosting/test/lagrange/hosting/domain_test.exs` already holds the domain examples with its `skip:` rows, so the mount adds the access matrix and the laws. Seed the project a `project_ref` names, so `NetworkGrant.grant` and `NextStepOffer.record` reach their policy. Confirm the answer another tenant gets from `Attachment.record_start` and `record_restore`: a `:rollback` error in place of a refusal is a hosting defect with its own change. Then remove `domains:` and its `reason:` from the config. {after: 4.1} {tier: standard} {tokens: 60000}
  Fault-injection plan: packages/lagrange_hosting/config/test.exs -- the seeded project is removed: the `NetworkGrant.grant` cell fails on `{:invalid, :project_ref}`
  Oracle: a matrix that reads an invalid input as a refusal passes `NetworkGrant.grant` for every actor, the member included.
  Verify: `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test --only derived`

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix openspec.check` and `openspec validate make-the-derived-suites-pass-the-domains-the-platform-drops --strict`; `git grep -n "make-the-derived-suites-pass" -- 'packages/*/config'` prints nothing. Verify each exits 0, the search 1. {no-behavior: gate runs} {tier: standard}
