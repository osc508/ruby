# frozen_string_literal: true

require_relative "test_helper"

class TextTest < Minitest::Test
  LINES = {
    "" => "",
    "  a \n\t b  " => "a b",
    "\e[1;31mred\e[0m text" => "red text",
    "\e]8;;https://example.com\e\\link\e]8;;\a" => "link",
    "\e(Bx" => "x",
    "\e]never ends" => "never ends",
    "│ a ──── b │" => "a b",
    "█████░░ 50%" => "50%",
    "⠋ Loading ⠙⠥ x" => "Loading ⠙⠥ x",
    "a\u00a0\u3000b\u0007c" => "a b c",
    "● on ✓" => "● on ✓"
  }.freeze

  PARTS = {
    "" => [],
    " kept  " => [" kept  "],
    "word " * 300 => ["#{"word " * 204}word", "word " * 95],
    "#{"a" * 600}\n#{"b b" * 200}" => ["a" * 600, "b b" * 200],
    "a\n#{"bb " * 400}" => ["a\n#{"bb " * 340}bb", "bb " * 59],
    "a#{"\n" * 2000}" => ["a"],
    "é" * 1000 => ["é" * 512, "é" * 488],
    "x#{"é" * 600}" => ["x#{"é" * 511}", "é" * 89],
    "😀" * 300 => ["😀" * 256, "😀" * 44]
  }.freeze

  def test_one_line
    LINES.each { |text, line| assert_equal line, OSC508.one_line(text) }
  end

  def test_split_text
    PARTS.each { |text, parts| assert_equal parts, OSC508.split_text(text) }
  end

  def test_caret
    assert_equal OSC508::Selection.new(3, 3), OSC508::Selection.caret(3)
  end
end
