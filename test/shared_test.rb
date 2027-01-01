# frozen_string_literal: true

require_relative "test_helper"

# The spec's shared examples: what a terminal sends, and what a program sends for a tree.
#
# replies.json and trees.json are copies of the ones in https://github.com/osc508/spec/tree/main/tests.
class SharedTest < Minitest::Test
  include OSC508
  include OSC508::Internals

  def self.examples(file)
    JSON.parse(File.read(File.join(__dir__, file), encoding: "UTF-8"), symbolize_names: true)
  end

  examples("replies.json").each do |example|
    define_method("test_reply: #{example[:name]}") do
      scanner = Scanner.new
      sequences = example[:reads].flat_map { |read| scanner.scan(read).first }
      events = sequences.filter_map { |sequence| Wire.read(sequence) }
      lines = example.dig(:node, :multiline) == true
      assert_equal example[:expect], events.map { |event| describe(event, lines) }
    end
  end

  examples("trees.json").each do |example|
    define_method("test_tree: #{example[:name]}") do
      tree = shared_tree(example[:tree])
      assert_equal example[:format], OSC508.format(tree)
      compiler = Compiler.new
      first = compiler.compile(tree, 2000)
      assert_equal example[:update], parse(Payloads.full_update(first, "t", 1))
      if example.key?(:then)
        change, = Payloads.changes(first, compiler.compile(shared_tree(example[:then]), 2000), 2)
        expected = example[:change]
        expected ? assert_equal(expected, parse(change)) : assert_nil(change)
      end
    end
  end

  private

  def parse(json)
    JSON.parse(json, symbolize_names: true)
  end

  # A message as the examples write it.
  def describe(event, lines)
    case event
    when Capabilities then { kind: "capabilities", **event.to_h.compact }
    when Demand then { kind: "demand", reason: event.resync ? 1 : 0 }
    when Idle then { kind: "idle" }
    else
      details = event.details
      details = details[:selection].to_h if details[:selection]
      details = { value: Text.typed(details[:value], lines) } if details[:value]
      { kind: "action", node: event.node, action: event.name.to_s, **details }
    end
  end

  # An element as the examples write it. It fails on a field that `Element` doesn't have.
  def element(json)
    fields = symbols(json, :role, :checked, :has_popup, :orientation, :live)
    fields[:actions]&.map!(&:to_sym)
    fields[:children] = fields[:children].map { |child| element(child) } if fields[:children]
    fields[:custom_actions]&.map! { |action| CustomAction.new(**action) }
    fields[:bounds] = Bounds.new(*fields[:bounds]) if fields[:bounds]
    fields[:selection] = Selection.new(**fields[:selection]) if fields[:selection]
    Element.new(fields.delete(:role), **fields)
  end

  # The fields, with symbols where JSON has strings.
  def symbols(json, *names)
    json.to_h { |name, value| [name, names.include?(name) && value.is_a?(String) ? value.to_sym : value] }
  end

  def shared_tree(json)
    fields = symbols(json, :presentation)
    fields[:region] = Region.new(**fields[:region]) if fields[:region]
    Tree.new(element(fields.delete(:root)), **fields)
  end
end
