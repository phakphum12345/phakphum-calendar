# Product documentation

This directory owns product scope and user-visible journey contracts.

- [Product scope and operating modes](PRODUCT_SCOPE_AND_USER_MODES.md) — mission, ownership boundaries, product users, compensation dimensions, invariants and evidence-based capability status.
- [User journeys and capability boundaries](USER_JOURNEYS_AND_CAPABILITY_BOUNDARIES.md) — end-to-end user journeys, authorization and failure states, acceptance evidence.
- [Adaptive Full-Screen Workspace specification](ADAPTIVE_FULL_SCREEN_WORKSPACE_SPEC.md) — app-wide responsive workspace, collapsible/scrollable navigation, full-screen layout, roster-grid ergonomics, accessibility, state separation and delivery sequence. Target specification only; implementation is not claimed.
- [Adaptive Full-Screen Workspace acceptance matrix](ADAPTIVE_FULL_SCREEN_WORKSPACE_ACCEPTANCE_MATRIX.md) — page coverage, viewport matrix, interaction/regression checks and evidence gates.

**Terminology rule:** Personal / Organization / Hybrid in `ShiftPayMode` describes shift-pay rule-source precedence. It must not be described as a global app/workspace selector unless a separate end-to-end implementation is verified. Workspace ownership, organization authorization, engagement relationship, compensation basis and payment frequency are distinct concepts.

- [Documentation library and Markdown import specification](DOCUMENTATION_LIBRARY_AND_MARKDOWN_IMPORT_SPEC.md) — proposed in-app documentation tree and safe Markdown import workflow. This remains a target specification; no app implementation is claimed.
