# Post-release status (unpublished follow-up)

## Implemented and remotely checked
- Buffer resize forced-width invariant rejected atomically; ScrollView integer state validation and vertical clipping.
- Textarea grapheme/display-cell seams, literal multiline paste, word movement/deletion, CRLF, live escaped array/history ownership.
- Layout cache, viewport-prefix work, cursor-row indexing and row-local freeze optimization.
- Pure Ruby provenance claims corrected; equal-output time/allocation/FFI probes preserve slower cases.
- Native image/tachyonfx binary packager, ABI loader, runtime dependency retention, complete-ABI gate, actual license notices, ABI symbol namespace.

## Actual verification
ab142af on existing neb: core622/0 with2 root-only pending, extension247/0 (textarea84), types11/0 TYPES OK, RBS/strict packages/check_crossterm/actionlint pass. LinuxRuby3.1 native packages install and execute bridge smoke without extension compilation. Real tachyonfx3.1/4.0 symbol merge retains both files.

## Still open (not silently declared done)
- OptionalNativeCI53160717623 at06b45b2:34compile success, ARMv7Ruby4.0/4.1 still running within120min. Complete packaging/ABI installation evidence required before binary publication.
- New runtime/API changes still carry old local build versions; never upload these modified source archives as0.1.0. Plan freshversions after acceptance.
- No universalperformance/fullupstreamparity claim: singlelineinput slower in measuredfixture; defaultwordpolicies differ; cold document-end still prefixwork; imageGVLholds.
- ImageGVL-release work requires Ruby-free ownership/interrupt safety proof; it is not implemented by packaging.
- RB45 patch was independently committed in another repository (0be8e22f50), currentremotecompatibility1test8assert passes; test/plan files there remain untracked and are not hidden in this product commit.
- Existing released0.6.1 +six0.1.0 gems unchanged. Defaultoriginmain20fa0e4; featurebranch only used for binaryCI. Do not overwriteoldtags.

Infrastructure follow-up: two owned regression/plan files committed as Omnia5b093b6e02 without other sessions' changes or push. Automated coverage is patch application/syntax/Store API visibility plus CLI source-wiring text, not CLI execution. Actual authenticated model resumes are separate runtime observations.
