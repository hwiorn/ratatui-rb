# RB40 controls slice
Allium: `docs/requirements/interact-controls.allium`

Start with Button and Checkbox as original Ruby controls compatible with existing focus/mouse routing. Callback invocation is explicit input behavior. Native Paragraph draws through Frame or Buffer. Disabled state suppresses activation. Follow-up slices now provide Select, ListPicker, TreeView, Menu and Dialog; all remain minimal original controls rather than full upstream API parity. Formal review is still required.

Write public-entrypoint failing tests, implement minimal controls, run interact suite/RBS/strict packaging, and preserve no-push/no-commit restriction. Tests cover event kinds, disabled controls, callbacks, real router and render bounds.
