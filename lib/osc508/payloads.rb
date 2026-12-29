# frozen_string_literal: true

require "json"

module OSC508
  # The JSON that messages carry (§8).
  module Payloads
    module_function

    # The whole tree, as an update that stands on its own.
    def full_update(tree, name, seq)
      head = {
        seq: seq,
        full: true,
        root: tree.root,
        focus: tree.focus,
        name: Text.clean(name, Compiler::MAX_TEXT),
        presentation: tree.presentation,
        region: tree.region
      }
      update(head, tree.nodes.values)
    end

    # What changed between two trees, and whether it has every node, which makes it no better than a full
    # update. Nil if nothing did. Nodes that have gone are left for the terminal to notice (§8.3).
    def changes(before, after, seq)
      head = { seq: seq }
      %i[root focus presentation region].each do |name|
        head[name] = after.public_send(name) if before.public_send(name) != after.public_send(name)
      end
      nodes = after.nodes.reject { |id, node| before.nodes[id] == node }.values
      return if nodes.empty? && head.size == 1

      [update(head, nodes), nodes.size == after.nodes.size]
    end

    def announcement(text, priority)
      JSON.generate({ text: Text.clean(text, Compiler::MAX_TEXT), priority: priority.to_s })
    end

    # Joins nodes that are JSON already.
    def update(head, nodes)
      json = JSON.generate(head)
      nodes.empty? ? json : %(#{json.chop},"nodes":[#{nodes.join(",")}]})
    end
  end
end
