# frozen_string_literal: true

require_relative "test_helper"

class ListTest < Minitest::Test
  Element = OSC508::Element

  LIST = Element.new(:listbox, key: "list", children: [
    Element.new(:option, key: "a"),
    Element.new(:group, key: "more", children: [Element.new(:option, key: "b")]),
    Element.new(:option, key: "c", hidden: true)
  ])

  def test_connect_list
    [
      [LIST, "a", false, "field", "a"],
      [LIST, "a", true, "a", nil],
      [LIST, "b", true, "b", nil],
      [LIST, "c", true, "field", nil],
      [LIST, "gone", true, "field", nil],
      [LIST, nil, true, "field", nil],
      [nil, "a", true, "field", nil]
    ].each do |list, current, at_item, focus, active|
      field, focused = Element.new(:combobox, key: "field").connect_list(list, current: current, at_item: at_item)
      assert_equal focus, focused
      assert_equal [active], [field.active_descendant]
      assert_equal list ? ["list"] : [], field.controls
      assert_equal !list.nil?, field.expanded
    end
  end

  def test_textbox_is_not_expanded
    field, focus = Element.new(:textbox, key: "field").connect_list(LIST, current: "a", at_item: false)
    assert_equal "field", focus
    assert_nil field.expanded
  end
end
