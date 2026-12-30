# frozen_string_literal: true

require_relative "test_helper"

class BoundsTest < Minitest::Test
  include OSC508

  def test_clip
    pane = Bounds.new(10, 5, 20, 10)
    {
      [12, 6, 3, 1] => [12, 6, 3, 1],
      [-5, -5, 80, 24] => [10, 5, 20, 10],
      [5, 14, 10, 4] => [10, 14, 5, 1],
      [25, 3, 10, 4] => [25, 5, 5, 2]
    }.each do |from, expected|
      assert_equal Bounds.new(*expected), Bounds.new(*from).clip(pane)
      assert_equal Bounds.new(*expected), pane.clip(Bounds.new(*from))
    end
  end

  def test_clip_to_nothing
    pane = Bounds.new(10, 5, 20, 10)
    [[30, 5, 5, 1], [10, 0, 5, 5], [12, 6, 0, 1], [12, 6, 3, -1]].each do |from|
      assert_nil Bounds.new(*from).clip(pane)
      assert_nil pane.clip(Bounds.new(*from))
    end
  end

  def test_union
    label = Bounds.new(2, 3, 6, 1)
    {
      [10, 3, 20, 1] => [2, 3, 28, 1],
      [-1, 5, 4, 2] => [-1, 3, 9, 4],
      [3, 3, 1, 1] => [2, 3, 6, 1],
      [50, 50, 0, 1] => [2, 3, 6, 1]
    }.each do |other, expected|
      assert_equal Bounds.new(*expected), label.union(Bounds.new(*other))
      assert_equal Bounds.new(*expected), Bounds.new(*other).union(label)
    end
  end
end
