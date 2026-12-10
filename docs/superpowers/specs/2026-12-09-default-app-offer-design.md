# Default app offer — Design

Date: 2026-12-09 · Status: approved by David in conversation. The per-format offer, asking it the first time, the
two buttons and "completely optional" are his. The rest was Claude's proposal, which he approved as a whole; the
details he did not see are marked **[call]**.

## Intent

Making Rokuon the default app for a format by hand is fiddly: Finder ▸ Get Info ▸ Open with ▸ Change All…, once per
format. David installed Rokuon and kept opening files with Open With. Rokuon should offer the shortcut when it is
useful: the first time Finder opens a format with Rokuon, it asks whether to open files of that format in Rokuon by
default. The offer is completely optional and says so.

## Goals, non-goals, anti-goals

- Goals: one click makes Rokuon the default app for the format just opened. Each format is asked about at most once,
  and only while Rokuon is not already its default. Nothing waits on an answer.
- Non-goals: a menu item or settings screen for default apps (Finder's Get Info stays the way back); offering formats
  the person has not opened in Rokuon; claiming formats at install time (`LSHandlerRank` stays `Alternate`).
- Anti-goals: a prompt at every launch, or one that comes back after it was answered; a default changed without the
  person choosing it; a modal dialog that stops the file from playing.

## Constraints

- `NSWorkspace.setDefaultApplication(at:toOpen:)` (macOS 12) sets the default per content type. Apple's header: "Some
  types require user consent before you can change their handlers. If a change requires user consent, the system will
  ask the user asynchronously before invoking the completion handler."
- Since macOS 26.4 every change of a file type's default shows macOS's own Use/Keep confirmation, one per type, and
  the call does not return until it is answered ([scriptingosx, March 2026](https://scriptingosx.com/2026/03/macos-26-4-brings-more-default-app-confirmation-prompts/)).
- Nothing documented tells a declined confirmation from a failure.
- Tests and previews never change the machine's real defaults: the LaunchServices calls sit behind a seam.

## Approaches

1. **One offer at first launch for the common formats** (WAV, MP3, M4A, AIFF, FLAC). One question, but up to five macOS
   confirmations in a row, asked before the person has shown which formats they use. Dropped.
2. **One offer per format, the first time Finder opens that format in Rokuon. Chosen (David's idea).** One question
   and at most one macOS confirmation at a time, asked when it is relevant. It is the shape of Windows' model, which
   offers the choice when a file type is first opened ([Microsoft Learn](https://learn.microsoft.com/windows/apps/develop/windows-integration/default-apps-platform)),
   and it explains before a system prompt, as [web.dev](https://web.dev/articles/permissions-best-practices) advises
   for permissions.
3. **Either of the above as a system alert or sheet.** It blocks the window and looks like system UI, which spec 4
   rules out (no system blue, not a default grey utility). Dropped.

## Design

**When.** Files that Finder hands to Rokuon (Open With, a double-click, a drop on the Dock icon) and that open: new
rows and rows already listed. Files dragged onto the window, File ▸ Open… and the + button never bring an offer: that
is building a playlist, not going around the default.

**Which format.** The content type of the file's extension. It is offered only when macOS declares the type (not a
dynamic one) and the type conforms to `public.audio`, the type Rokuon claims in its Info.plist **[call]**. Two
extensions of one type (`aif`, `aiff`) are one format. The card names the format by the opened file's extension in
capitals.

**When not.** A format whose default app is Rokuon already, judged by bundle identifier so that any copy of Rokuon
counts **[call]**, and a format that has been answered.

**One at a time.** Offers queue in the order the files opened, and the next one appears when the current one is
answered. A format already waiting is not queued again.

**Memory.** Either answer is kept for that format in the app's preferences, and the format is never offered again. An
offer still showing when the app quits is not kept, so it comes back the next time Finder opens that format.

**Switch default.** Keeps the answer, takes the card away, then asks macOS to make the running Rokuon the default for
that type. macOS may ask the person to confirm. Rokuon shows nothing afterwards; a failure goes to the log as
`error.logSummary`. The requests are not chained, so a confirmation left unanswered never holds up a later one
**[call]**.

**Leave as is.** Keeps the answer and takes the card away. Nothing else happens.

**Never in the way.** While the card shows, the file plays and everything else works.

**Wording.**

- Title: `Open MP3 files in Rokuon by default?`
- Body: `Completely optional: Rokuon works the same either way. macOS may ask you to confirm.`
- Buttons: **Switch default** (primary, lime) and **Leave as is** (secondary, outlined).

**Look.** A card under the list, above the footer, where the list's own notices appear. It is drawn like
`InlineNotice` (surface fill, hairline outline, row radius) with the title, the body and the two buttons side by side,
stacked when the window is too narrow **[call]**. It appears and goes without animation **[call]**. Both buttons are
reached with the keyboard and labelled by their titles.

```
┌──────────────────────────────────────┐
│ Open MP3 files in Rokuon by default? │
│ Completely optional: Rokuon works    │
│ the same either way. macOS may ask   │
│ you to confirm.                      │
│                                      │
│ ( Switch default )  ( Leave as is )  │
└──────────────────────────────────────┘
```

**Where it lives.** `AppFeature`, because it is about files Finder opens and the app's place in macOS, not about one
of the four features. No new module and no dependency change.

- A seam over LaunchServices (is Rokuon the default for a type; make it the default), with a live implementation over
  `NSWorkspace` and a public fake. Only `AppModel.live()` builds the live one.
- An `@Observable` model for the queue and the memory, owned by `AppModel`, with `UserDefaults` passed in.
- The card with a title and two buttons is a reusable control in `DesignSystem`, shown in its gallery.
- A preview state and scenes for the window with the card, at the default and the minimum window size.

## Left to the builder

Names, the preference key, how the Finder route reaches the model, and the exact list of tests.

## Research

- Windows offers "how do you want to open this" when a file type is first opened after a new app claims it, normally
  once per type ([The Old New Thing](https://devblogs.microsoft.com/oldnewthing/20181016-00/?p=99985)), and apps cannot
  change defaults without the person acting in system UI.
- Default-browser prompts at launch are the disliked pattern: Mozilla planned to drop first-run prompts for onboarding
  ([bug 1306045](https://bugzilla.mozilla.org/show_bug.cgi?id=1306045)), and Brave users object to prompts on the
  second to fourth launch ([forum](https://community.brave.app/t/default-browser-nagging/212600)).
- IINA reportedly has an in-app "Set as default application" control with audio, video and playlist types
  ([forum report](https://community.firecore.com/t/infuse-7-8-1-macos-default-file-association/50668)); no Mac player
  was found that asks per format on open.
- Apple's Human Interface Guidelines say nothing specific about asking to be the default app.
