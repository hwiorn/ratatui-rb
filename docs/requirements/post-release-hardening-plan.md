# Post-release improvements
Contract: post-release-hardening.allium. Existing functionality is preserved except rejecting invalid resize/state inputs.

Reuse core Native platform/ABI roster and workflow mechanisms. Keep extension binary packaging separate from core source packaging; preserve ratatui-rb runtime dependency and only remove rb_sys (build-only). Pack .so/.bundle under ABI directories with a Ruby loader. Build and verify all declared ABIs/platforms before publication; do not claim cross-platform artifacts from a Linux-only test.

TDD order: resize rejection and atomicity; ScrollView invalid offsets and vertical clipping; native package missing ABI/dependencies/loader/archive tests; native Linux real compiler-free install; CI matrix validation. Add time-boundary tests to FadeTo without changing upstream interpolation. Refresh stale docs. All development/tests on existing neb instance. Existing tags and published0.1.0 artifacts immutable. New release requires verification and independent review.

GVL/per-cell allocation changes require isolated measurements and a separate safety plan, not speculative edits. Full upstream parity remains out of scope.
