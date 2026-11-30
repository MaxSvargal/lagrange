## Context

The waste unit's only output is in the journal; a failed run cannot be read by the accounts that must fix it.

## Evidence

- MEASURED 2026-11-30 on 130: `getfacl` of `/home/dev2/.claude/projects` shows `user:lagrange-steward:r-x` and a default entry for it; `ls -l` of the transcripts (names and modes only) over every transcript of dev2 shows 12 files of mode 0600 (9 with an ACL), 1721 of 0640 with an ACL and 185 of 0660 with none, and the transcript checked with getfacl has `user:lagrange-steward:r-x #effective:---` with `mask::---`. A file made with mode 0600 under a default ACL gets mask `---`, so the steward's grant does not reach it. 185 older `-rw-rw----` files have no ACL at all.
- The unreadable file reaches `File.stream!`: `lagrange@a38b3fcc8:packages/lagrange_loop/lib/lagrange/loop/waste.ex:60`, called from `lagrange@a38b3fcc8:packages/lagrange_loop/lib/lagrange/loop/waste.ex:45`; `File.stat/2` of the path works with execute on the directories, so only the read raises `File.Error` and the mix task exits 1.
- The drafts directory is `root:root 0755` (`ls -ld`), so the steward could not write a draft either; that path runs only when a class grew (`lagrange@a38b3fcc8:packages/lagrange_loop/lib/lagrange/loop/waste.ex:289`) and is not the cause of this run.
- The alert text: `lagrange@a38b3fcc8:packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:155`.

## Decisions

### D1. Skip and name an unreadable transcript

`Waste.scan/3` reads each file with `File.read/1`; an error line `unread PATH: reason` goes to stderr and the file is left out.

### D2. The log file

`StandardOutput=append:` and `StandardError=append:` of `lagrange_waste_log` under `lagrange_waste_log_dir`, group `lagrange_loop_group`, directory mode 2770, `UMask=0027` so the file is 0640 of group `loopers`.

### D3. The alert

The health unit passes `LAGRANGE_UNIT_LOGS=UNIT=PATH`; the root collector writes `lasterr-system.txt` ("UNIT TAB last non-empty line", 300 bytes at most) for each failed system unit with a log; `HealthPass.Units` appends it to the cause. No other unit is touched.

### D4. Masked grants stay open

A mode 0600 transcript stays unreadable to the steward until the accounts' files are 0640 or a mask is set. Options: (a) recommended, a person sets the loop accounts' umask to 0027 and reruns `lagrange-waste-access`; (b) the access script widens the mask on each run.

## Risks

- Group members can delete the log (directory mode 2770).
