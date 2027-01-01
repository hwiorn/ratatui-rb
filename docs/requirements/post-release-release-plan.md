# Next versioned release, not a retag

Published0.6.1 and six0.1.0 source gems are immutable. Contract: post-release-hardening.allium, textarea-unicode.allium. After full source review and ABI CI verification, release core0.6.3 (resize invariant + build symbol namespace) and changed optional gems at0.1.1: textarea, tui-widgets, image, tachyonfx. Spinner/interact remain0.1.0 unless compatibility data requires a change. Coordinate core first, then source+binary extensions; preserve all old tags.

Build the native binaries from the exact 0.1.1 tagged source, not by relabeling 0.1.0 CI artifacts. The earlier 0.1.0 workflow82/82 is architecture/ABI proof only; rerun all build/package/verify gates on immutable tagged 0.1.1 source before RubyGems push. Source gem remains fallback. Binary gem retains ratatui-rb runtime dependency and no rb_sys installer; verify on target Ruby without compiler tools, including core compatible binary. Image/GVL caveat remains. No release action is triggered by this plan.

Acceptance: GitHub CI+native core, extension full ABI matrix, check artifact SHA256 and RubyGems conflicts, first publish core0.6.3 via existing OIDC workflow (or controlled equivalent after CI); only then publish extension0.1.1 source/platform packages using authorized RubyGems MFA, verify registry SHA and clean-gem-home installs. Explicit user authorization of publishing applies after actual review/verification; never infer approval from build success alone.

The attempted v0.6.2 tag is retained and unpublished: native Windows CI failed because optional gem constants appeared in a core-only RBS coverage check. The fix has a regression covering optional gems preloaded and passed remote12/0/type checks. No old tag is overwritten; the new core patch version is0.6.3.
