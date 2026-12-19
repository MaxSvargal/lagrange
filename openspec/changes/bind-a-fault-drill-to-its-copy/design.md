## Decisions

- D1: the drill's repo is `Lagrange.Loop.DrillRepo`, started on `profile.database`, and passed to every Ash call as `context: %{data_layer: %{repo: repo}}`. Alternative, a dynamic repo in the process dictionary: rejected, a call without it would silently use the default repo.
- D2: the repo is asked `select current_database()` and must name the profile's database; this refuses a repo that was handed in or configured to another one.
- D3: the OS user is `id -un`, compared with `profile.user`.
- D4: the poll reads alerts that are open or closed after the injection, and dates a detection at the later of the alert's insertion and the injection.
