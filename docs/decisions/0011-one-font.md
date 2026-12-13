# 0011. One font for every device: Inter, served by the application

- Status: accepted
- Date: 2026-12-13
- Issue: #302

## Context

The pages used the system font of the device. A line of text took a different width on macOS, on the Linux runner of the checks, on Android and on Windows: three runs of the checks failed on the runner after they passed on macOS, one of them a real overflow seen only there (#288), and the pictures of a screen check showed the text as macOS draws it only.

## Options

- The system font, as before: the checks keep differing between machines, and the look on other systems stays unchecked.
- The system examples run in a Linux container like the runner: the checks agree, but users still get different fonts.
- One web font for every device, kept in the application.

## Decision

Inter 5.3.0 of the package `@fontsource-variable/inter` (SIL Open Font License 1.1), its variable files of four subsets, Latin and its extension, Cyrillic and its extension, kept in `app/assets/fonts` beside the licence. `_base.scss` declares them with their ranges of letters; Propshaft serves them with the other assets. The package is not a dependency: Propshaft finds the files a stylesheet names only among the assets of the application, and the four files do not change.

## Consequences

A browser downloads, once, only the subsets of the letters of its page: 133 KB for a Latvian page, 152 KB for a Russian one. Until they arrive it shows the system font (`font-display: swap`). Inter is about 5% wider than the font of macOS, so some lines take one line more. A newer version of Inter is taken by hand, with a screen check; Renovate does not see it.
