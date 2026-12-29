# Planned for Mirai

Mirai is alpha software. This is what may come next, in no fixed order and without dates.
What is finished is in the [README](../README.md) and leaves this page. Gaming has
[a list of its own](GAMING-ROADMAP.md); [the app plan](APP-PLAN.md) has the older decisions.

## Next ideas

- [ ] **Try the agents for real.** Give Claude Code, Codex, ZCode and Hermes a small safe task
  each from the [Agents page](AGENTS.md#the-agents-page), now and at a time. Try the sidebar chat
  with real Gemini and Mistral keys. So far the tests use stand-ins for all of them.
- [ ] **Several bars on one screen**, like KDE's panels: each with its own parts, edge, length and
  way to hide. Today each screen has one bar, which may have an order of its own.
- [ ] **Skulk on [Rt](https://github.com/CyrixJD115/Rt)**, as the first app of the desktop whose
  window is made with it. `skulkd` stays the one engine.
- [ ] **A round of bug hunting** through the dock, island, sidebars, widgets and Den.

## Built, but not yet tried for real

- [ ] The installer's package step on a computer where packages are missing. Its tests use a
  stand-in for pacman.
- [ ] A phone, RGB lights, a dictation model and a game controller with the pages made for them.
- [ ] Plugins and add-ons fetched from the net with `den get`.

## Later

- [ ] Move Den, Lupus Guard and Pawprint from Iced to Rt or Qt Quick, one at a time. Their logic
  is already in crates without a window.
