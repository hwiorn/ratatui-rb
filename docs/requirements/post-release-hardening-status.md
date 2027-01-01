# Post-release status (unpublished follow-up)

## Implemented and remotely checked
- Buffer resize forced-width invariant rejected atomically; ScrollView integer state validation and vertical clipping.
- Textarea grapheme/display-cell seams, literal multiline paste, word movement/deletion, CRLF, live escaped array/history ownership.
- Layout cache, viewport-prefix work, cursor-row indexing and row-local freeze optimization.
- Pure Ruby provenance claims corrected; equal-output time/allocation/FFI probes preserve slower cases.
- Native image/tachyonfx binary packager, ABI loader, runtime dependency retention, complete-ABI gate, actual license notices, ABI symbol namespace.

## Actual verification
At ab142af on existing neb: core 622/0 with 2 root-only pending, extensions 247/0 (textarea84), types11/0 TYPES OK, RBS/strict packages/check_crossterm/actionlint passed. The later 0.6.2/0.1.1 versions have focused passing tests and strict package builds; final full verification remains required. Source core0.6.2 plus image/tachyonfx0.1.1 installed and loaded in separate neb GEM_HOME. Linux Ruby3.1 optional native binaries installed and executed bridge smoke without extension compilation. Real tachyonfx3.1/4.0 symbol merge retains both files.

Optional native matrix 53160717623 at 06b45b2 (0.1.0 architecture validation) completed 82/82 successful jobs including package, platform/Ruby ABI install verification and release artifact. Downloaded 18 gems and SHA256SUMS, all hashes match. This is not a 0.1.1 binary release; rebuild at its exact release commit and reverify before publishing.

## Still open (not silently declared done)
- Source review and fresh whole-suite checks for the coordinated 0.6.2/0.1.1 release, then an immutable tag and the same full 0.1.1 matrix. No new binary or source publication has occurred.
- No universal performance/full upstream parity claim: single-line input is slower in the measured fixture; default word policies differ; cold document-end still performs prefix work; image encoding holds the GVL.
- Image GVL release requires a Ruby-free ownership/interrupt safety proof; packaging does not implement it.
- Existing released 0.6.1 + six 0.1.0 gems and tags remain unchanged. Origin main is still the published 20fa0e4; only the feature branch has been pushed for validation.

Infrastructure follow-up: two owned regression/plan files committed as Omnia5b093b6e02 without other sessions' changes or push. Automated coverage is patch application/syntax/Store API visibility plus CLI source-wiring text, not CLI execution. Actual authenticated model resumes are separate runtime observations.
