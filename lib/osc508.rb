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

  # Text as one line, for a label. It takes out what only means something to the eye: colors and other
  # escape sequences, box drawing and blocks, a braille pattern on its own, which is a frame of a
  # spinner, and the spaces and line breaks that line things up.
  def self.one_line(text)
    Text.one_line(text)
  end

  # Splits text into parts that each fit into one label or one announcement, which are cut off
  # otherwise. It splits at line ends or spaces if it can, and drops the spaces there. Empty text has no
  # parts.
  def self.split_text(text)
    Text.split(text, Compiler::MAX_TEXT)
  end

  private_constant :Compiled, :Compiler, :Formatter, :Payloads, :Placed, :Scanner, :Text, :Wire
end
