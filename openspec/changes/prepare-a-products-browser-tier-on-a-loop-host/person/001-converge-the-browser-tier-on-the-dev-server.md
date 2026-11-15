Recommended: run it as the loop owner once task 2.2 has landed on the dev server, then record the result as `MEASURED <date>`
Blast-radius: coupled
Command: mix host.converge --host loop

# Converge the browser tier on the dev server

Add `assets: assets` to the RESHER row of the host declaration, run `mix host.converge --host loop`, then as `dev1` run RESHER's `mix prepush` and confirm the browser tier starts. Record the result as `MEASURED <date>` in the change's design or tasks.
