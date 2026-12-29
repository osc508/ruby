# frozen_string_literal: true

module OSC508
  # Why a tree can't be sent. These are bugs in the program: the terminal would turn the tree down too,
  # and it still has the last one that could be sent.
  class TreeError < StandardError
    REASONS = {
      too_deep: "the tree is more than 64 levels deep",
      too_many_children: "an element has more than 2000 children",
      too_many_nodes: "the tree has more nodes than the terminal takes",
      too_large: "the update is larger than the terminal takes"
    }.freeze
    private_constant :REASONS

    # `:too_deep`, `:too_many_children`, `:too_many_nodes` or `:too_large`.
    attr_reader :code

    def initialize(code)
      super("osc508: #{REASONS.fetch(code)}")
      @code = code
    end
  end
end
