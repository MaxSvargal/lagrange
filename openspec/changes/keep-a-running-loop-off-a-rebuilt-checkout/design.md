## D1. Fixed code per run

Open: preload every module of the loop's applications at start
(cheap, keeps one build) versus a per-run `_build` copy (APFS/reflink
clone, isolates compiles). The coder picks the first unless a test
shows a recompile still reaches a running VM.
