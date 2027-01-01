# Changelog

The protocol is a draft, so expect breaking changes in 0.x releases.

## [0.5.1](https://github.com/osc508/ruby/releases/tag/v0.5.1) - 2027-01-01

- `orientation` on an element says that it runs another way than is usual for its role, such as `:vertical` on a slider that goes up and down. It tells people which arrow keys to press. `format` writes it as `orientation=vertical`. It needs a terminal that follows draft 0.3.28, and others ignore it.

## [0.5.0](https://github.com/osc508/ruby/releases/tag/v0.5.0) - 2026-12-31

- **Breaking:** `hidden` on an element is gone, and the spec no longer has it. Leave the element out of the tree instead, which does the same and sends less.
- `Element#connect_list` connects a text field to the list that it filters, and says where the focus belongs: on the field while the user types, and on an item once they've gone to it. Programs did this by hand before, and it's easy to get wrong.
- `has_popup` on an element says that it opens a menu, listbox, tree, grid or dialog, such as `:menu` on a button that opens a menu. Without it, screen readers don't say that there's a menu. `format` writes it as `has_popup=menu`. It needs a terminal that follows the next draft of the spec, and others ignore it.
- `OSC508.one_line` makes text one line for a label: it takes out colors and other escape sequences, box drawing, spinners and the spaces that line things up. `OSC508.split_text` splits text that's too long for one label or announcement, at line ends or spaces, where it would be cut off otherwise. Neither happens by itself, because indentation means something in code.
- `Selection.caret` describes a caret, without giving its place twice.
- The documentation says which roles can be required and disabled, and that "mixed" is only for check boxes and menu items that work like them.

## [0.4.1](https://github.com/osc508/ruby/releases/tag/v0.4.1) - 2026-12-31

- `hidden` on an element keeps it, and everything inside it, from screen readers. Leaving the element out does the same and sends less, so use it only where that's hard.
- `Bounds#clip` cuts bounds to the screen or a pane, and gives `nil` if nothing of them is left. `Bounds#union` is the smallest rectangle around two. Programs did this by hand before.

## [0.4.0](https://github.com/osc508/ruby/releases/tag/v0.4.0) - 2026-12-29

The first release of OSC 508 for Ruby. It needs Ruby 3.2 or later, has no dependencies, and isn't tied to a TUI framework. Its version starts at 0.4.0 to match the other libraries.

It follows [draft 0.3.26 of the spec](https://osc508.github.io/specification/0.3.26/).
