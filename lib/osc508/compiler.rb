# frozen_string_literal: true

require "json"

module OSC508
  # What the client needs to know about an element that the terminal has.
  Placed = Data.define(:key, :actions, :custom, :lines)

  # A tree with ids. Nodes are kept as their JSON, so a later change to the program's strings can't reach
  # them.
  Compiled = Data.define(:root, :focus, :presentation, :region, :nodes, :placed)

  # Gives elements ids that stay the same for as long as their keys do.
  class Compiler
    # Limits that hold whatever the terminal advertises (§13).
    MAX_DEPTH = 64
    MAX_CHILDREN = 2000
    MAX_TEXT = 1024
    MAX_VALUE = 16 * 1024
    MAX_CUSTOM_ACTIONS = 16
    # The most columns or rows a terminal can have.
    MAX_CELLS = 65_535

    Entry = Struct.new(:element, :id, :key, :children)
    private_constant :Entry

    def initialize
      @ids = {}
      @last = 0
    end

    def compile(tree, max_nodes)
      # Ids first, because relationships can point forwards.
      entries = []
      used = {}
      root = place(tree.root, "\0root", 1, max_nodes, entries, used)

      nodes = {}
      placed = {}
      entries.each do |entry|
        wired = Compiler.wire(entry.element)
        nodes[entry.id] = JSON.generate(node(entry, wired, used))
        placed[entry.id] = Placed.new(
          key: entry.key,
          actions: wired[:actions] || [],
          custom: (wired[:custom_actions] || []).map { |action| action[:id] },
          lines: Compiler.lines?(entry.element)
        )
      end
      # Drops ids that have been gone a while, so scrolling through a long history doesn't keep every row
      # of it.
      @ids = used if @ids.size >= 4096 + 4 * used.size

      Compiled.new(
        root: root,
        focus: used.fetch(tree.focus.to_s, root),
        presentation: tree.presentation.to_s,
        region: region(tree.region),
        nodes: nodes,
        placed: placed
      )
    end

    # Copies an element, making it fit the limits (§13) and the rules on text (§12.1). Text that's too
    # long is cut.
    def self.wire(element)
      # A secret's value stays here, and so does how long it is (§12.3).
      value = nil
      unless element.value.nil? || element.secret
        value = Text.clean(element.value, MAX_VALUE, lines: lines?(element))
      end
      {
        role: element.role.to_s,
        label: text(element.label),
        value: value,
        description: text(element.description),
        placeholder: text(element.placeholder),
        lang: text(element.lang),
        # The custom ones are listed by their labels instead (§9.1).
        actions: some(element.actions.map(&:to_sym) - [:custom]),
        custom_actions: custom_actions(element),
        selected: state(element.selected),
        checked: element.checked.to_s == "mixed" ? "mixed" : state(element.checked),
        expanded: state(element.expanded),
        pressed: state(element.pressed),
        has_popup: element.has_popup&.to_s,
        orientation: element.orientation&.to_s,
        busy: flag(element.busy),
        disabled: flag(element.disabled),
        required: flag(element.required),
        invalid: flag(element.invalid),
        secret: flag(element.secret),
        multiline: flag(element.multiline),
        multiselectable: flag(element.multiselectable),
        readonly: flag(element.readonly),
        num: number(element.num),
        min: number(element.min),
        max: number(element.max),
        step: number(element.step),
        pos: positive(element.pos),
        size: positive(element.size),
        level: positive(element.level),
        rows: positive(element.rows),
        cols: positive(element.cols),
        row: index(element.row),
        col: index(element.col),
        live: element.live&.to_s,
        selection: selection(element, value),
        bounds: element.bounds && cells(element.bounds)
      }
    end

    # Whether an element's value can have more than one line.
    def self.lines?(element)
      element.multiline || %w[document code log].include?(element.role.to_s) ? true : false
    end

    class << self
      private

      def text(value)
        value = value.to_s
        Text.clean(value, MAX_TEXT) unless value.empty?
      end

      def custom_actions(element)
        custom = element.custom_actions.select { |action| action.id.between?(1, 65_535) }
        some(custom.first(MAX_CUSTOM_ACTIONS).map do |action|
          { id: action.id, label: Text.clean(action.label, MAX_TEXT) }
        end)
      end

      def selection(element, value)
        return if element.selection.nil? || element.secret

        length = value.to_s.length
        {
          anchor: element.selection.anchor.clamp(0, length),
          focus: element.selection.focus.clamp(0, length)
        }
      end

      def some(array)
        array unless array.empty?
      end

      # One that can be there and false.
      def state(value)
        value.nil? ? nil : !!value
      end

      # One that's only sent if it's true.
      def flag(value)
        true if value
      end

      # A number that JSON has. JSON would write a Rational or a BigDecimal as a string.
      def number(value)
        return value if value.nil? || value.is_a?(Integer)

        value = value.to_f
        value if value.finite?
      end

      def index(value)
        value unless value.nil? || value.negative?
      end

      def positive(value)
        value if value&.positive?
      end

      # The cells that bounds cover, without what's above or to the left of the screen (§7.5).
      def cells(bounds)
        left, width = span(bounds.col, bounds.cols)
        top, height = span(bounds.row, bounds.rows)
        [left, top, width, height]
      end

      def span(start, length)
        first = start.clamp(0, MAX_CELLS)
        [first, (start + length - first).clamp(0, MAX_CELLS)]
      end
    end

    private

    # Gives an element and what's inside it their ids, and returns its own.
    def place(element, fallback, depth, max_nodes, entries, used)
      raise TreeError, :too_deep if depth > MAX_DEPTH
      raise TreeError, :too_many_children if element.children.size > MAX_CHILDREN
      raise TreeError, :too_many_nodes if used.size >= max_nodes

      name = element.key.to_s
      # A second element with a key is named after its place, so that the rest of the tree still gets
      # through.
      own = !name.empty? && !used.key?(name)
      name = fallback unless own
      name += "\0" while used.key?(name)
      id = used[name] = (@ids[name] ||= (@last += 1))
      # Actions name the element the way the program did, even if that was with a symbol.
      entry = Entry.new(element, id, own ? element.key : name)
      entries << entry
      entry.children = element.children.each_with_index.map do |child, index|
        place(child, "#{name}\0/#{index}", depth + 1, max_nodes, entries, used)
      end
      id
    end

    def node(entry, wired, used)
      element = entry.element
      {
        id: entry.id,
        **wired,
        children: related(entry.children),
        labelled_by: related(used.values_at(*element.labelled_by.map(&:to_s))),
        described_by: related(used.values_at(*element.described_by.map(&:to_s))),
        controls: related(used.values_at(*element.controls.map(&:to_s))),
        active_descendant: used[element.active_descendant.to_s]
      }.compact
    end

    # Ids, without those of elements that aren't in the tree.
    def related(ids)
      ids = ids.compact
      ids unless ids.empty?
    end

    def region(region)
      return unless region&.rows&.between?(1, MAX_CELLS)
      return { rows: region.rows } unless region.cursor && (0...region.rows).cover?(region.cursor)

      { rows: region.rows, cursor: region.cursor }
    end
  end
end
