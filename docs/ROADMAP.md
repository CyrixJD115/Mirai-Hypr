# Planned for Mirai

Mirai is alpha software. This is what may come next, in no fixed order and without dates.
What is finished is in the [guides](../README.md#guides) and leaves this page. Gaming has
[a list of its own](GAMING-ROADMAP.md); [the app plan](APP-PLAN.md) has the older decisions.

## Next ideas

- [ ] **Try the agents for real.** Give Claude Code, Codex, ZCode and Hermes a small safe task
  each from the [Agents page](AGENTS.md#the-agents-page), now and at a time. Try the sidebar chat
  with real Gemini and Mistral keys. So far the tests use stand-ins for all of them.
- [ ] **Skulk on [Rt](https://github.com/CyrixJD115/Rt)**, as Mirai Den and Pawprint are. `skulkd` stays the one engine.
- [ ] **Sen** (線, "line" or "connection"): one place for programs and their updates, from Arch, the
  AUR, Flatpak and AppImages. An idea so far, not a plan.
  - An app of its own with its own repository and a window made with Rt. Den, Fyzen Explorer and
    the shell ask it over one small interface, and each works without it.
  - It takes over the updater. Today [Den](../apps/crates/den-core/src/system.rs) asks Arch, the AUR and
    Flatpak one after the other each time, while the [shell's widget](../shell/services/Updates.qml)
    counts Arch alone, on a clock of its own. One check, kept for both, is quicker and gives one number.
  - Den keeps its page for updates and the backup before them. Fyzen can ask which program a file
    belongs to, and hand over an AppImage. Its launcher entries have the key `X-Fyzen-AppImage`.
  - First only looking and AppImages, then Flatpak, and Arch packages last. Never a partial upgrade.
- [ ] **A round of bug hunting** through the panels, island, sidebars, widgets and Den.

## Built, but not yet tried for real

- [ ] **[Panels](PANELS.md)** on several real screens, with touch and with a controller, and files dropped
  from other programs. The tests use one screen that nobody sees.
- [ ] The installer's package step on a computer where packages are missing. Its tests use a
  stand-in for pacman.
- [ ] A phone, RGB lights, a dictation model and a game controller with the pages made for them, and the other
  things [Mirai Den](NEW-DEN.md#not-tried-for-real) knows only from stand-ins.
- [ ] Films with [Pawprint](PAWPRINT.md) on an AMD or NVIDIA encoder, with a real microphone, and pictures of HDR screens.
- [ ] Plugins and add-ons fetched from the net with `den get`.

## Later

- [ ] Move Lupus Guard and what is left of Den from Iced to Rt or Qt Quick. Their logic
  is already in crates without a window.
