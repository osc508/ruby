# frozen_string_literal: true

module OSC508
  # An action of the program's own (§9.2). The `id` is from 1 to 65535.
  CustomAction = Data.define(:id, :label)

  # A caret, when both ends are equal, or a selection, as indexes into an element's `value`. They count
  # characters, as `String#[]` and `String#length` do.
  Selection = Data.define(:anchor, :focus) do
    # A caret, with nothing selected.
    def self.caret(index)
      new(index, index)
    end
  end

  # A rectangle of cells, relative to the program's region: the whole screen for a fullscreen program.
  # Terminals use it to show what a screen reader is reading, so give it to the focused element and to
  # those that take actions. `col` and `row` count from 0.
  Bounds = Data.define(:col, :row, :cols, :rows) do
    # The part that's inside `to`, such as the screen or the pane that the element is in. It's nil if no
    # cell of it is.
    def clip(to)
      left = [col, to.col].max
      top = [row, to.row].max
      width = [col + cols, to.col + to.cols].min - left
      height = [row + rows, to.row + to.rows].min - top
      with(col: left, row: top, cols: width, rows: height) if width.positive? && height.positive?
    end

    # The smallest rectangle around both, such as for a label and the field next to it. One without
    # cells doesn't count.
    def union(other)
      return self unless other.cols.positive? && other.rows.positive?
      return other unless cols.positive? && rows.positive?

      left = [col, other.col].min
      top = [row, other.row].min
      width = [col + cols, other.col + other.cols].max - left
      height = [row + rows, other.row + other.rows].max - top
      with(col: left, row: top, cols: width, rows: height)
    end
  end

  # The part of the screen an inline program draws in (§7.5). `cursor` is the region's row the cursor is
  # on after a frame, from 0. It's the last one if it's left out.
  Region = Data.define(:rows, :cursor) do
    def initialize(rows:, cursor: nil)
      super
    end
  end

  # One control and what's inside it (§7.3). Fields left out aren't sent.
  #
  #     OSC508::Element.new(:option, key: "file:main.rb", label: "main.rb", actions: [:click])
  #
  # `role`::
  #   What the element is, such as `:button`. Roles are ARIA's (§7.6).
  # `key`::
  #   A string or a symbol that names the element. It has to be the same from one tree to the next for
  #   the terminal to see it as the same element. Use something that belongs to the thing shown, such as
  #   a file's path, rather than its row. Keys are unique in the whole tree. An element with no key is
  #   named after its parent and its place in it, and so is one whose key is already taken.
  #
  #   Items in a list need a key. Without one, an item that scrolls into another's place looks like the
  #   same item with a new label (§7.2).
  # `actions`::
  #   The names of the actions the element accepts, such as `:click` (§9.1). The terminal offers no
  #   others.
  # `custom_actions`::
  #   Actions of the program's own, as `CustomAction` objects.
  # `selected`::
  #   `false` says the element can be selected but isn't, which is different from leaving it out.
  #   `checked`, `expanded` and `pressed` work the same way.
  # `checked`::
  #   `true`, `false` or `:mixed`, which is only for a `checkbox` or `menuitemcheckbox` that stands for
  #   several others, when only some of them are checked (§7.3). Terminals take it for false on a
  #   `radio`, `menuitemradio` or `switch`.
  # `has_popup`::
  #   What it opens, such as a menu for a button that opens one: `:menu`, `:listbox`, `:tree`, `:grid` or
  #   `:dialog`. `expanded` says whether that's open now.
  # `orientation`::
  #   Which way it runs, `:horizontal` or `:vertical`, if that isn't the usual way for its role. It tells
  #   people which arrow keys to press. A `slider`, `tablist`, `toolbar`, `menubar` and `separator` are
  #   usually horizontal. A `scrollbar`, `listbox`, `menu` and `tree` are usually vertical, and a
  #   `radiogroup` has no usual way. Other roles can't have it (§7.3).
  # `disabled`::
  #   Whether the element can't be used now. Only for a `button`, `link`, `checkbox`, `switch`, `radio`,
  #   `radiogroup`, `textbox`, `searchbox`, `combobox`, `listbox`, `option`, `slider`, `spinbutton`,
  #   `scrollbar`, `menu`, `menubar`, `menuitem`, `menuitemcheckbox`, `menuitemradio`, `tablist`, `tab`,
  #   `tree`, `treeitem`, `grid`, `row`, `gridcell`, `columnheader`, `rowheader`, `group`, `toolbar`, or
  #   a `separator` that can have the focus (§7.3).
  # `required`::
  #   Whether the element has to be filled in. Only for a `checkbox`, `switch`, `radiogroup`, `textbox`,
  #   `searchbox`, `combobox`, `listbox`, `tree`, `spinbutton`, `gridcell`, `columnheader` or `rowheader`
  #   (§7.3). A choice between radio buttons is required as a whole, so set it on the `radiogroup` and
  #   not on each `radio`.
  # `secret`::
  #   Whether the element is a secret. Its value is never sent (§12.3).
  # `pos` and `size`::
  #   The element's place in its list, from 1, and how many there are. That may be more than the elements
  #   present, for long lists that only include what's on screen.
  # `row` and `col`::
  #   The place of a cell in its table, from 0.
  # `live`::
  #   How changes to the element are announced: `:off`, `:polite` or `:assertive` (§7.4).
  # `labelled_by`, `described_by`, `controls` and `active_descendant`::
  #   Keys of other elements in the tree. The first three are arrays.
  class Element < Data.define(
    :role, :key, :label, :value, :description, :placeholder, :lang,
    :actions, :custom_actions,
    :selected, :checked, :expanded, :pressed, :has_popup, :orientation,
    :busy, :disabled, :required, :invalid, :secret, :multiline, :multiselectable, :readonly,
    :num, :min, :max, :step,
    :pos, :size, :level, :rows, :cols, :row, :col,
    :live, :selection, :bounds,
    :labelled_by, :described_by, :controls, :active_descendant,
    :children
  )
    def self.new(role, **fields)
      super(role: role, **fields)
    end

    def initialize(
      role:, key: nil, label: nil, value: nil, description: nil, placeholder: nil, lang: nil,
      actions: [], custom_actions: [],
      selected: nil, checked: nil, expanded: nil, pressed: nil, has_popup: nil, orientation: nil,
      busy: false, disabled: false, required: false, invalid: false, secret: false,
      multiline: false, multiselectable: false, readonly: false,
      num: nil, min: nil, max: nil, step: nil,
      pos: nil, size: nil, level: nil, rows: nil, cols: nil, row: nil, col: nil,
      live: nil, selection: nil, bounds: nil,
      labelled_by: [], described_by: [], controls: [], active_descendant: nil,
      children: []
    )
      super
    end

    # Connects this text field to the list that it filters (§7.10). It gives a copy of the field, and the
    # key to use as the tree's `focus`:
    #
    #     field, focus = field.connect_list(list, current: "main.rb", at_item: false)
    #
    # The list is nil while it isn't showing. `current` is the key of the item that Enter would choose.
    # `at_item` is whether the user went to that item, such as with the arrow keys. It has to be false
    # again as soon as a key edits the text or moves the caret, because screen readers only echo typing
    # while the field has the focus.
    #
    # The copy has `controls` and `active_descendant`, and `expanded` if it's a combobox. An item that
    # isn't in the list doesn't count. The field and the list need keys.
    def connect_list(list, current:, at_item:)
      current = nil unless current && list&.shows?(current)
      field = with(
        expanded: role == :combobox ? !list.nil? : expanded,
        controls: [list&.key].compact,
        active_descendant: at_item ? nil : current
      )
      [field, (at_item && current) || key]
    end

    protected

    # Whether something inside has the key.
    def shows?(key)
      children.any? { |child| child.key == key || child.shows?(key) }
    end
  end

  # A program's whole interface, as it is on screen now.
  #
  # `root`::
  #   The outermost `Element`.
  # `focus`::
  #   The key of the element the user's attention is on. Left out, or missing from the tree, means the
  #   root.
  # `presentation`::
  #   Whether the tree stands in for the terminal's text, `:replace`, or adds to it, `:supplement`
  #   (§11.3).
  # `region`::
  #   The `Region` an inline program draws in. Left out for fullscreen programs.
  class Tree < Data.define(:root, :focus, :presentation, :region)
    def self.new(root, **fields)
      super(root: root, **fields)
    end

    def initialize(root:, focus: nil, presentation: :replace, region: nil)
      super
    end
  end

  # Something a consumer, such as a screen reader, asked the program to do.
  #
  # `key`::
  #   The key of the element to act on, as the program gave it.
  # `name`::
  #   What to do, as a symbol, such as `:click` (§9.1).
  # `custom_id`::
  #   For `:custom`, the id of one of the element's `custom_actions`.
  # `value`::
  #   For `:set_value`, unless `num` is there. It has no control characters, except for line breaks and
  #   tabs if the element is multiline.
  # `num`::
  #   For `:set_value` on an element with a number.
  # `selection`::
  #   For `:set_selection`.
  Action = Data.define(:key, :name, :custom_id, :value, :num, :selection) do
    def initialize(key:, name:, custom_id: nil, value: nil, num: nil, selection: nil)
      super
    end
  end
end
