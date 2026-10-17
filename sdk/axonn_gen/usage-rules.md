# AxonnGen usage rules

## Generators

- Each `mix axonn_gen.gen.*` task writes its code and a test once; after
  that both belong to the application. A second run changes nothing.
- `axonn_gen.gen.accounts`: sign-up and sign-in with a password.
- `axonn_gen.gen.organizations`: organizations, members, roles and
  invitations.
- `axonn_gen.gen.owner_area`: a password-protected area at `/owner`.
- `axonn_gen.gen.entity`, `.field`, `.relation`, `.page`, `.operation`,
  `.acceptance`: see the README's table.

## Scoping

- An entity's plan `scope` is `visitor` (the default), `account` or
  `organization` (`AxonnGen.Plan.scope/1`).
- A `visitor` resource has no authorizer. Its operations filter by
  `visitor_id`, which the controller writes from the session.
- An `account` or `organization` resource comes from
  `AxonnGen.Resources.Scoped`, with `Ash.Policy.Authorizer` and
  policies that deny anything they do not allow:
  - `account`: create needs an actor; read, update and destroy need the
    row's `user` to be the actor.
  - `organization`: read needs `<App>.Accounts.Checks.Member`; each
    operation needs `{<App>.Accounts.Checks.Role, operation: slug}`. The
    tenant is `organization_id`.
- Read and write as the person, passing `actor:` and `tenant:`. Only a
  resource with `Ash.Policy.Authorizer` is safe to read across people.

## Roles

- `<App>.Accounts.Roles` holds the matrix (`AxonnGen.Accounts.roles/1`):
  - `owner` and `admin` may run every operation;
  - `member` may run every operation except a delete;
  - roles the plan names add to or override these.
- An operation outside an organization entity is not in the matrix and
  is always allowed. A page hides a form the person's role may not run.
- An organization always keeps an owner. Owners and admins manage
  members; only an owner grants or removes `owner`.

## Never hand-edit

- The owner attributes (`visitor_id`, `user_id`, `organization_id`) stay
  `public? false`, so no request parameter can set them.
- Never remove a scoped resource's policies or its authorizer. Change
  what a role may run in `<App>.Accounts.Roles`'s `@matrix`, which the
  `Role` check reads.
