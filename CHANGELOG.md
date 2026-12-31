# Changelog

The protocol is a draft, so expect breaking changes in 0.x releases.

## 0.4.2 - not released yet

- `Element#connect_list` connects a text field to the list that it filters, and says where the focus belongs: on the field while the user types, and on an item once they've gone to it. Programs did this by hand before, and it's easy to get wrong.

## [0.4.1](https://github.com/osc508/ruby/releases/tag/v0.4.1) - 2026-12-31

- `hidden` on an element keeps it, and everything inside it, from screen readers. Leaving the element out does the same and sends less, so use it only where that's hard.
- `Bounds#clip` cuts bounds to the screen or a pane, and gives `nil` if nothing of them is left. `Bounds#union` is the smallest rectangle around two. Programs did this by hand before.

## [0.4.0](https://github.com/osc508/ruby/releases/tag/v0.4.0) - 2026-12-29

The first release of OSC 508 for Ruby. It needs Ruby 3.2 or later, has no dependencies, and isn't tied to a TUI framework. Its version starts at 0.4.0 to match the other libraries.

It follows [draft 0.3.26 of the spec](https://osc508.github.io/specification/0.3.26/).
