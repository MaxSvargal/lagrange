## Context

`browser_deps.yml` sets a fact from the rows and installs the libraries (`lagrange@493844003:packages/lagrange_host/priv/ansible/roles/loop_host/tasks/browser_deps.yml:1-25`); the AppArmor profile attaches by exact path with a wildcard for the Playwright revision (`lagrange@493844003:packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:282-286`). The one existing download in a role is `get_url` in `lagrange@493844003:packages/lagrange_host/priv/ansible/roles/objects/tasks/host.yml:2`.

## Decisions

- **D1. Chrome for Testing with sha256.** See the table of the proposal; the pin is the reason.
- **D2. A versioned directory and a link.** `/opt/lagrange-browsers/chrome-V/` kept per version, the link switched last, so a failed download or hash leaves the working one.
- **D3. The row declares it.** Only hosts that serve the row carry it, as with `assets` and `packages`.
- **D4. The profile attaches by the versioned path.** `/opt/lagrange-browsers/chrome-*/chrome`; the link's target, not the link, is what AppArmor sees.

## Evidence

- `lagrange@493844003:packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:77-90`: the library list a Chrome of this kind needs on Ubuntu 24.04.
- `lagrange@493844003:packages/lagrange_host/priv/ansible/roles/loop_host/tasks/apparmor_browser.yml:1-12`: how the profile and its read-back are built.
- Not verified here: the Chrome for Testing download URL layout and that it publishes no checksums (knowledge of the project, no network read in this lane); task 1.1 reads them before the tests.

## Risks / Trade-offs

- [The archive host is unreachable at converge] -> the versioned directory already installed is kept and the converge warns, as the package refresh does.
- [Chrome for Testing drops an old version] -> the hash names a file the role caches on the host; the bump is the remedy.
