---
description: Web pages and front-end markup — semantics, accessibility, safety, weight.
globs: "**/*.html, **/*.htm, **/*.css, **/*.scss, **/*.vue, **/*.svelte"
---

- Semantic HTML first: one `h1`, headings in order, landmarks, real `button` and `a` elements; ARIA only where no element does the job.
- Accessibility is part of done (WCAG 2.1 AA): text alternatives for images, labels for inputs, visible focus, full keyboard operation, sufficient contrast, no information by colour alone, reduced motion respected.
- Responsive from narrow to wide; no fixed widths that force horizontal scrolling.
- Never insert untrusted text as HTML; no inline event handlers; third-party scripts are pinned with integrity hashes and kept to what is needed.
- Anything sent to the browser is public: no keys, internal addresses or comments about internals.
- Images have dimensions and a modern format; scripts and styles that are not needed for first paint are deferred.
- Text for users is plain and consistent with the rest of the site; no placeholder copy in a finished page.
- Verify: the HTML validator and the project build; open the page and check it with keyboard only; then `make verify`.
