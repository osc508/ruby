# frozen_string_literal: true

require_relative "osc508/version"
require_relative "osc508/element"
require_relative "osc508/tree_error"
require_relative "osc508/text"
require_relative "osc508/compiler"
require_relative "osc508/payloads"
require_relative "osc508/wire"
require_relative "osc508/scanner"
require_relative "osc508/formatter"
require_relative "osc508/client"

# Adds OSC 508 support to terminal programs, to make them accessible.
module OSC508
  # Writes a tree out as it would be sent, for a test to compare, one element to a line, without a
  # terminal (§11.5):
  #
  #     group "Files"
  #       option "main.rb" selected 1/2 [click] *
  #
  # The focus is marked with a star. Don't log the result: it has everything that's on screen in it
  # (§12.4).
  def self.format(tree)
    Formatter.format(tree)
  end

  private_constant :Compiled, :Compiler, :Formatter, :Payloads, :Placed, :Scanner, :Text, :Wire
end
