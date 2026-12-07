# AI Support Chat

## Included
- Thai-language chat screen accessible from the app bar via **AI Support**.
- Suggested prompts for incomplete roster parsing, shift codes, pre-sync checks, and Excel/CSV imports.
- Versioned local knowledge base (`2026-11-29.1`) with deterministic Thai/English topic matching for shift transactions, Shift Pay evidence, imports, and Calendar preview/sync.
- Local answers show the source document path and knowledge-base version so users can distinguish documented guidance from model-generated content.
- Local analysis of pasted CSV/TSV-style tables using the existing `AiRosterAnalyzer`; reports row counts, uncertain duty types, low confidence, and date warnings.

## Safety and current limits
- No network request or external AI provider is used.
- The page does not automatically read the active roster, write data, or trigger Google Calendar sync.
- Pasted table data is analyzed in memory only; results are advisory and never applied automatically.
- Users must verify all shift codes, dates, names, and times against the source before saving or syncing.
- Excel file picking, automatic access to the currently loaded roster, and a live AI provider are not connected yet.

## Current implementation boundary
The offline assistant answers only from its bundled, deterministic knowledge entries and cites the corresponding repository document path/version. Pasted CSV/TSV analysis remains an in-memory deterministic check. It does not retrieve the live document repository at runtime, read the active roster, access Excel files directly, call an LLM, search the web, or apply changes.

## Next integration step
Connect source-specific adapters and an explicitly selected roster context to a typed support service. Keep provider secrets server-side, minimize data sent to any provider, and require explicit user review before applying proposals or syncing.
