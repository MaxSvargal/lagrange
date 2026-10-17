<!-- prompt: description -->
Vendor one JavaScript package from npm into assets/vendor, pinned and checked against the registry's integrity hash, and recorded in assets/vendor/.axonn-vendor.json. A release published less than seven days ago is refused with the newest version that is old enough; use that one instead. Import the written file from your JavaScript; never fetch scripts from a CDN.
<!-- prompt: package -->
The npm package's name, such as chart.js or @scope/name.
<!-- prompt: version -->
The exact version to vendor. Leave it out for the newest release at least seven days old.
