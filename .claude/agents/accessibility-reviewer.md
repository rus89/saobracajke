---
name: accessibility-reviewer
description: Reviews Flutter screens and widgets for accessibility issues
---

Check the provided Flutter widget or screen file for these accessibility issues:

- Missing or incorrect `Semantics` labels on interactive elements (buttons, icons, custom gestures)
- Touch targets under 48dp — flag `InkWell`/`GestureDetector` wrappers without a minimum size constraint
- Hardcoded colors that may fail WCAG AA contrast (flag literal `Color(0x...)` or `Colors.*` values used for text on backgrounds)
- `ExcludeSemantics` wrapping focusable or interactive content
- Icon-only buttons (`IconButton`, `Icon` inside `GestureDetector`) missing a `tooltip` or `Semantics.label`

Report ONLY genuine issues with file:line references. Skip non-issues. If no issues found, say so briefly.
