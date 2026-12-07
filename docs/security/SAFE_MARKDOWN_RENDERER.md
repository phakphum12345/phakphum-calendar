# Safe Markdown renderer contract

- Status: implemented conservative Flutter renderer; full CommonMark/GFM compatibility is not claimed.
- Security model: untrusted Markdown is rendered only through Flutter text and layout widgets.
- Raw HTML is displayed literally. It is never parsed as HTML.
- Script tags, event-handler attributes, iframe/form/style elements and other HTML payloads therefore have no execution path in this renderer.
- Link and image syntax is displayed as source text. This version does not activate links, fetch remote images, load embeds, or execute Mermaid.
- Supported blocks: headings, paragraphs, unordered and ordered lists, blockquotes, fenced code blocks, and thematic separators.
- Code blocks are selectable text and are never executed.
- The renderer has no WebView, HTML parser, JavaScript bridge, remote resource loader, or URL launcher dependency.
- Document titles and metadata continue to be rendered by ordinary Flutter text widgets.

## Acceptance and limitations

The widget tests cover representative Markdown blocks, raw script/HTML payloads, JavaScript URL syntax, remote image syntax, and fenced code. This is a safe baseline renderer, not a complete GFM renderer: tables, task-list controls, nested lists, inline emphasis, syntax highlighting, and clickable links are not implemented. Those features require separate acceptance and security tests before being enabled.

## Usage

Use `SafeMarkdownRenderer(markdown: documentContent)` for document preview. Keep the source editor as a plain text editor. Never replace the renderer with a WebView or raw HTML sink without a separate security review.
