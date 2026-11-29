## Why

Every deploy of a generated app builds its release in the dev sandbox
with `MIX_ENV=prod` (`packages/lagrange_hosting/lib/lagrange/hosting/publish/phases.ex:188`).
The sandbox image's prewarmed set compiles the dependencies for `dev` and
`test` only (`packages/lagrange_hosting/priv/ansible/roles/sandbox_prewarm/files/prewarm-build.sh:42`),
so the release compiles every dependency for `prod` from nothing. That
build passes the 900 s step limit (`packages/lagrange_hosting/lib/lagrange/hosting/schema.ex:16`)
on every Axonn deploy today. The deploy then falls back to starting from
source, and the sandbox's reads are slow for the whole 15 minutes the
build holds its CPU.

Consumer: Axonn `steady-the-studio-through-build-and-deploy`, task 5.1.

## What Changes

- The prewarm build also runs `MIX_ENV=prod mix deps.compile`, and the
  prewarmed set carries `_build/prod`, so a release compiles only the
  app's own code.
- A release that still fails within the limit keeps today's behaviour:
  the deploy starts from source and logs why.

## Impact

`packages/lagrange_hosting/priv/ansible/roles/sandbox_prewarm/files/prewarm-build.sh`,
and its test; the prewarm copy in `Lagrange.Hosting.Schema` already copies every `_build/*/lib/*`. The sandbox
image is rebuilt once; image size grows by the prod dependency build.
