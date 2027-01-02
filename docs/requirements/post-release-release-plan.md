# Next versioned release, not a retag

Published0.6.1 and six0.1.0 source gems are immutable. Contract: post-release-hardening.allium, textarea-unicode.allium. After full source review and ABI CI verification, release core0.6.3 (resize invariant + build symbol namespace) and changed optional gems at0.1.1: textarea, tui-widgets, image, tachyonfx. Spinner/interact remain0.1.0 unless compatibility data requires a change. Coordinate core first, then source+binary extensions; preserve all old tags.

Build the native binaries from the exact 0.1.1 tagged source, not by relabeling 0.1.0 CI artifacts. The earlier 0.1.0 workflow82/82 is architecture/ABI proof only; rerun all build/package/verify gates on immutable tagged 0.1.1 source before RubyGems push. Source gem remains fallback. Binary gem retains ratatui-rb runtime dependency and no rb_sys installer; verify on target Ruby without compiler tools, including core compatible binary. Image/GVL caveat remains. No release action is triggered by this plan.

Acceptance: GitHub CI+native core, extension full ABI matrix, check artifact SHA256 and RubyGems conflicts, first publish core0.6.3 via existing OIDC workflow (or controlled equivalent after CI); only then publish extension0.1.1 source/platform packages using authorized RubyGems MFA, verify registry SHA and clean-gem-home installs. Explicit user authorization of publishing applies after actual review/verification; never infer approval from build success alone.

The attempted v0.6.2 tag is retained and unpublished: native Windows CI failed because optional gem constants appeared in a core-only RBS coverage check. The fix has a regression covering optional gems preloaded and passed remote12/0/type checks. No old tag is overwritten; the new core patch version is0.6.3.

Extension gems are published by `.github/workflows/extension-publish.yml` with RubyGems trusted publishing, like the core, instead of one MFA prompt per file. Each gem needs a trusted publisher for that workflow file and the `release` environment, and the environment has to admit `optional-native-v*` tags. Order: release the core, push the `optional-native-v*` tag, wait for its binary run, then start the publishing workflow on the tag with the id of that run. It takes only binaries whose run succeeded for the same commit, skips published files and stops when a published binary differs.

Core 0.6.5 fixes input on Linux. `Terminal#clear` asks for the cursor position, which created crossterm's reader on standard input before the first `Events.poll` had prepared it; every poll then raised "unexpected end of file". `clear` prepares the reader first. Should that fail, `clear` itself raises the RuntimeError that only the polls raised before.

Evidence on Linux for `spec/terminal_input_spec.rb`, "reads keys when the terminal was cleared before the first poll":

- Without the change (`ext/ratatui_rb/src/terminal.rs` of fc339b8, Linux 6.8 x86_64, Ruby 3.1.2) the child ends with "unexpected end of file (RuntimeError)" from `poll`. With it the example passes.
- CI run 53287626456 of 9f9bb7a names the example in its log and has no failures on ubuntu-latest with Ruby 3.1, 3.4 and 4.0 (626 examples each) and on macos-latest with Ruby 4.0. So does run 53289084212 of 573c3d1, which only changes versions.
- The whole suite on the Linux instance at 9f9bb7a: 651 examples, 0 failures, 2 pending.
- The raw output of these runs, without and with the change, is in `docs/requirements/evidence/clear-before-poll-linux.log`.
