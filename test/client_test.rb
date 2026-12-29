# frozen_string_literal: true

require_relative "test_helper"

class ClientTest < Minitest::Test
  include OSC508

  DEMAND = "\e[?508;2y"
  RESYNC = "\e[?508;2;1y"
  IDLE = "\e[?508;3y"
  ATTRIBUTES = "\e[?62;22c"

  # A client, and a terminal at the other end of its escape sequences.
  class Fake
    attr_reader :client, :written, :actions, :flushes

    def initialize(supported: true, answers: true, **options)
      @written = []
      @actions = []
      @flushes = 0
      @supported = supported
      @answers = answers
      @replies = []
      @client = OSC508::Client.new("test", self, on_action: @actions.method(:push), **options)
      @client.start
      reply
    end

    def write(data)
      @written << data
      @replies << "\e[?2508;2$y" if data.include?("\e[?2508$p") && @supported
      @replies << ATTRIBUTES if data.include?("\e[c")
    end

    def flush
      @flushes += 1
    end

    def reply
      @client.feed(@replies.shift) while @answers && @replies.any?
    end

    def messages(kind)
      partial = +""
      @written.join.scan(/\e\]508;t=#{kind}([^;]*);([^\e]*)/).filter_map do |params, payload|
        partial << payload
        next if params.include?(":m=1")

        message = JSON.parse(partial.unpack1("m"), symbolize_names: true)
        partial = +""
        message
      end
    end

    def updates
      messages("update")
    end

    def full
      updates.map { |update| update.key?(:full) }
    end
  end

  def encode(value)
    [JSON.generate(value)].pack("m0")
  end

  def files(*labels, focus: labels.first)
    options = labels.map { |label| Element.new(:option, key: label, label: label, actions: [:click]) }
    Tree.new(Element.new(:listbox, key: "list", label: "Files", children: options), focus: focus)
  end

  def group(*children, **fields)
    Tree.new(Element.new(:group, children: children), **fields)
  end

  def test_sends_only_the_query_to_a_terminal_without_the_protocol
    fake = Fake.new(supported: false)
    fake.client.feed(DEMAND)
    fake.client.publish(files("a"))
    assert_equal ["\e[?2508$p\e[c"], fake.written
    assert_equal false, fake.client.supported?
    refute_predicate fake.client, :wanted?
  end

  def test_repeats_the_session_key
    fake = Fake.new
    fake.written.clear
    fake.client.feed("\e[?508;1;1;4;1024;10000;7;12345;54321;33333y#{DEMAND}")
    fake.client.publish(files("a", "b"))
    fake.client.publish(files("a", "b", focus: "b"))
    fake.client.announce("hi")
    fake.client.clear
    # The terminal starts a session over if the mode is set again.
    fake.client.feed("\e[?508;1;1;4;1024;10000;7;1;2;3y#{DEMAND}")
    fake.client.publish(files(*Array.new(9) { |n| "#{n}#{"x" * 900}" }))
    [
      "t=update:f=1:k=12345.54321.33333;",
      "t=update:k=12345.54321.33333;",
      "t=announce:k=12345.54321.33333;",
      "t=clear:k=12345.54321.33333\e\\",
      "t=update:f=1:k=1.2.3:i="
    ].each { |start| assert_includes fake.written.join, start }
    assert(fake.written.all? { |sequence| sequence.include?(":k=") && sequence.bytesize <= 4096 })
    # The next session has its own.
    fake.client.suspend(timeout: 0)
    fake.client.resume
    fake.client.feed(DEMAND)
    fake.client.publish(files("a"))
    assert_includes fake.written.last, "t=update:f=1;"
  end

  def test_sends_a_full_tree_on_demand_then_only_what_changed
    fake = Fake.new(text_actions: true)
    assert_equal "\e[?2508h\e[?2509h\e[?2510h", fake.written[1]
    fake.client.publish(files("a", "b"))
    assert_empty fake.updates

    fake.client.feed("\e[?508;1;1;4;1024;10000;7y#{DEMAND}")
    fake.client.publish(files("a", "b"))
    fake.client.publish(files("a", "b"))
    fake.client.publish(files("a", "b", focus: "b"))
    fake.client.publish(files("a", "b", "c"))
    full, focus, added = fake.updates
    assert_equal(
      {
        seq: 1,
        full: true,
        root: 1,
        focus: 2,
        name: "test",
        presentation: "replace",
        region: nil,
        nodes: [
          { id: 1, role: "listbox", label: "Files", children: [2, 3] },
          { id: 2, role: "option", label: "a", actions: ["click"] },
          { id: 3, role: "option", label: "b", actions: ["click"] }
        ]
      },
      full
    )
    assert_equal({ seq: 2, focus: 3 }, focus)
    assert_equal([1, 4], added[:nodes].map { |node| node[:id] })
    assert_equal 2, added[:focus]
  end

  def test_stops_sending_changes_if_the_terminal_keeps_losing_them
    {
      RESYNC => [true, false, true, false, true, false, true, true, true, true],
      DEMAND => [true, false] * 5
    }.each do |demand, full|
      fake = Fake.new
      5.times do |turn|
        fake.client.feed(turn.zero? ? DEMAND : demand)
        fake.client.publish(files("a", "b", "c", "x#{turn}"))
        fake.client.publish(files("a", "b", "c", "y#{turn}"))
      end
      assert_equal full, fake.full
      fake.client.feed(IDLE)
      refute_predicate fake.client, :wanted?
    end
  end

  def test_numbers_the_chunks_of_a_long_message
    fake = Fake.new
    fake.client.feed(DEMAND)
    fake.client.publish(files(*Array.new(300) { |n| "file number #{n}" }))
    chunks = fake.written.grep(/t=update/)
    assert_operator chunks.size, :>, 2
    assert(chunks.all? { |chunk| chunk.bytesize <= 4096 })
    assert_equal((0...chunks.size).to_a, chunks.map { |chunk| chunk[/:n=(\d+)/, 1].to_i })
    assert_equal([true] * (chunks.size - 1) + [false], chunks.map { |chunk| chunk.include?(":m=1") })
    assert_equal 301, fake.updates.first[:nodes].size
  end

  def test_takes_the_largest_chunks_a_terminal_can_offer
    fake = Fake.new
    fake.client.feed("\e[?508;1;1;999999999999;999999999999;999999999999;7y#{DEMAND}")
    big = Element.new(:code, value: "x" * 16 * 1024)
    assert_nil fake.client.publish(group(*[big] * 20))
    assert_equal 21, fake.updates.first[:nodes].size
  end

  def test_flushes_what_it_writes
    fake = Fake.new
    assert_equal fake.written.size, fake.flushes
  end

  def test_passes_on_the_actions_an_element_listed
    fake = Fake.new(text_actions: true)
    fake.client.feed(DEMAND)
    fake.client.publish(
      group(
        Element.new(
          :button,
          key: "go",
          label: "Go",
          actions: [:click],
          custom_actions: [CustomAction.new(id: 3, label: "Stage")]
        ),
        Element.new(:searchbox, key: :query, label: "Query", actions: %i[set_value set_selection])
      )
    )
    data = "abc\e[?508;4;0;2;1y\e[A\e[?508;4;0;2;2y\e[?508;4;0;2;12;3y\e[?508;4;0;9;1y" \
           "\e]508;t=action:node=3:do=set_value;#{encode({ value: "naïve" })}\e\\" \
           "\e]508;t=action:node=3:do=set_selection;#{encode({ anchor: 1, focus: 2 })}\a"
    refute(data.each_char.any? { |character| fake.client.feed(character) })
    assert_equal(
      [
        Action.new(key: "go", name: :click),
        Action.new(key: "go", name: :custom, custom_id: 3),
        Action.new(key: :query, name: :set_value, value: "naïve"),
        Action.new(key: :query, name: :set_selection, selection: Selection.new(1, 2))
      ],
      fake.actions
    )
    assert_equal Encoding::UTF_8, fake.actions[2].value.encoding
  end

  def test_says_whether_input_was_only_the_protocols
    {
      DEMAND => true,
      DEMAND + IDLE => true,
      "\e[?2508;2$y" => true,
      "\e[?508;9y" => true,
      "\e]508;t=x;\e\\" => true,
      "" => false,
      "j" => false,
      "j#{DEMAND}" => false,
      "#{DEMAND}j" => false,
      "#{DEMAND}\n" => false,
      "#{DEMAND}\e" => false,
      "\e#{DEMAND}" => false,
      "\e[?62;c" => false,
      "\e[?2026;2$y" => false,
      "\e]508;t=x;\e[?62;c" => false
    }.each do |data, own|
      client = Fake.new.client
      # A sequence that was cut short doesn't get in the way of a whole one.
      client.feed("\e[?5")
      assert_equal own, client.feed(data), data.inspect
    end
  end

  def test_reads_input_that_isnt_whole_characters
    fake = Fake.new
    refute fake.client.feed("\xc3".b)
    refute fake.client.feed("\xa9\xff#{DEMAND}")
    assert_predicate fake.client, :wanted?
  end

  def test_announces_only_while_something_is_listening
    fake = Fake.new
    fake.client.announce("Nobody")
    fake.client.feed(DEMAND)
    fake.client.announce("Copied\n2 files")
    fake.client.announce("Disk full", priority: :assertive)
    assert_equal(
      [{ text: "Copied 2 files", priority: "polite" }, { text: "Disk full", priority: "assertive" }],
      fake.messages("announce")
    )
  end

  def test_suspends_and_resumes
    fake = Fake.new
    fake.client.feed(DEMAND)
    refute fake.client.suspend(timeout: 0)
    assert_equal "\e[?2508l\e[c", fake.written.last
    fake.client.feed(DEMAND)
    refute_predicate fake.client, :wanted?
    fake.reply
    assert_predicate fake.client, :drained?
    fake.client.resume
    assert_equal "\e[?2508h\e[?2509h", fake.written.last
    fake.client.feed(DEMAND)
    assert_predicate fake.client, :wanted?
    fake.client.publish(files("a"))
    assert fake.updates.last[:full]
  end

  def test_close_waits_for_every_answer_from_another_thread
    fake = Fake.new(answers: false)
    fake.client.feed("\e[?2508;2$y")
    closing = Thread.new { fake.client.close(timeout: 10) }
    Thread.pass until closing.stop?
    fake.client.feed(ATTRIBUTES)
    assert_nil closing.join(0.05)
    fake.client.feed(ATTRIBUTES)
    assert closing.join(5)
    assert_equal true, closing.value
    assert_equal ["\e[?2508h\e[?2509h", "\e[?2508l\e[c"], fake.written.drop(1)
  end

  def test_close_gives_up_on_a_terminal_that_never_answers
    refute Fake.new(answers: false).client.close(timeout: 0.01)
  end

  def test_callbacks_can_use_the_client_from_another_thread
    fake = nil
    fake = Fake.new(on_demand: -> { Thread.new { fake.client.publish(files("a")) }.join(5) })
    fake.client.feed(DEMAND)
    assert_equal 1, fake.updates.size
  end

  def test_an_answer_to_someone_elses_question_isnt_a_no
    fake = Fake.new(answers: false)
    fake.client.feed(ATTRIBUTES)
    assert_equal false, fake.client.supported?
    fake.client.feed("\e[?2508;2$y")
    assert_equal true, fake.client.supported?
    fake.client.close(timeout: 0)
    fake.client.feed(ATTRIBUTES)
    refute_predicate fake.client, :drained?
    fake.client.feed(ATTRIBUTES)
    assert_predicate fake.client, :drained?
  end

  def test_cleans_and_cuts_text_and_keeps_secrets
    fake = Fake.new
    fake.client.feed(DEMAND)
    fake.client.publish(
      group(
        Element.new(:text, label: "a\e[31m\nb\xff"),
        Element.new(:text, label: "é" * 2000),
        Element.new(:code, value: "one\n\ttwo\r"),
        Element.new(:textbox, value: "hunter2", secret: true, selection: Selection.new(7, 7)),
        Element.new(:textbox, value: "👋 hi", selection: Selection.new(0, 99)),
        Element.new(:textbox, value: ""),
        Element.new(:status, value: "")
      )
    )
    nodes = fake.updates.first[:nodes].drop(1)
    assert_equal "a [31m b\ufffd", nodes[0][:label]
    assert_operator nodes[1][:label].bytesize, :<=, 1024
    assert nodes[1][:label].end_with?("é…")
    assert_equal "one\n\ttwo ", nodes[2][:value]
    assert_equal({ id: 5, role: "textbox", secret: true }, nodes[3])
    assert_equal({ anchor: 0, focus: 4 }, nodes[4][:selection])
    assert_equal({ id: 7, role: "textbox", value: "" }, nodes[5])
    assert_equal({ id: 8, role: "status", value: "" }, nodes[6])
  end

  def test_sends_text_in_any_encoding_as_utf8
    texts = ["é".b, "é".encode("ISO-8859-1"), "é".encode("UTF-16LE"), "é".dup.force_encoding("UTF-7")]
    texts.each do |text|
      assert_equal 'text "é"', OSC508.format(Tree.new(Element.new(:text, label: text)))
    end
    assert_equal "text \"\ufffd\"", OSC508.format(Tree.new(Element.new(:text, label: "\xe9".b)))
  end

  def test_says_why_a_tree_cant_be_sent
    fake = Fake.new
    fake.client.feed(DEMAND)
    deep = Element.new(:text)
    70.times { deep = Element.new(:group, children: [deep]) }
    big = Element.new(:code, value: "x" * 16 * 1024)
    {
      too_deep: Tree.new(deep),
      too_many_children: files(*("0".."2000")),
      too_many_nodes: files(*("0".."1999")),
      too_large: group(*[big] * 20)
    }.each do |code, tree|
      error = fake.client.publish(tree)
      assert_instance_of TreeError, error
      assert_equal code, error.code
    end
    assert_empty fake.updates
    assert_nil fake.client.publish(files("a"))
    assert_equal 1, fake.updates.size
  end

  def test_names_an_element_after_its_place_if_its_key_is_taken
    fake = Fake.new
    fake.client.feed(DEMAND)
    fake.client.publish(files("a", "b", "a"))
    fake.client.publish(files("a", "b", "a"))
    assert_equal 1, fake.updates.size
    fake.client.feed("\e[?508;4;0;2;1y\e[?508;4;0;4;1y")
    assert_equal ["a", "list\0/2"], fake.actions.map(&:key)
  end

  def test_keys_can_be_symbols_and_strings_at_once
    tree = group(
      Element.new(:text, key: :name, label: "Name"),
      Element.new(:textbox, key: "field", labelled_by: ["name"]),
      focus: :field
    )
    assert_equal "group\n  text \"Name\"\n  textbox *", OSC508.format(tree)
    fake = Fake.new
    fake.client.feed(DEMAND)
    fake.client.publish(tree)
    update = fake.updates.first
    assert_equal 3, update[:focus]
    assert_equal [2], update[:nodes].last[:labelled_by]
  end

  def test_sends_only_numbers_that_terminals_take
    fake = Fake.new
    fake.client.feed(DEMAND)
    infinity = Float::INFINITY
    fake.client.publish(
      group(
        Element.new(
          :progressbar, num: Float::NAN, min: -infinity, max: infinity, bounds: Bounds.new(-1, 2, 4, 1)
        ),
        Element.new(:option, pos: 0, size: -3, row: -1, col: 0),
        Element.new(:slider, num: -0.5, min: -1, max: 1, step: Rational(1, 10)),
        region: Region.new(4, 9)
      )
    )
    update = fake.updates.first
    assert_equal({ rows: 4 }, update[:region])
    assert_equal(
      [
        { id: 2, role: "progressbar", bounds: [0, 2, 3, 1] },
        { id: 3, role: "option", col: 0 },
        { id: 4, role: "slider", num: -0.5, min: -1, max: 1, step: 0.1 }
      ],
      update[:nodes].drop(1)
    )

    # More rows than a terminal can have is no region.
    fake.client.publish(Tree.new(Element.new(:group), region: Region.new(65_536)))
    assert_nil fake.updates.last.fetch(:region)
  end

  def test_takes_control_characters_out_of_values_from_outside
    fake = Fake.new(text_actions: true)
    fake.client.feed(DEMAND)
    fake.client.publish(
      group(
        Element.new(:textbox, actions: [:set_value]),
        Element.new(:textbox, multiline: true, actions: [:set_value])
      )
    )
    payload = encode({ value: "ls\n\t\e[2J\u009brm\r" })
    [2, 3].each { |node| fake.client.feed("\e]508;t=action:node=#{node}:do=set_value;#{payload}\e\\") }
    assert_equal ["ls[2Jrm", "ls\n\t[2Jrm"], fake.actions.map(&:value)
  end

  def test_format
    assert_equal(
      "listbox \"Files\"\n  option \"a\" [click] *\n  option \"b\" [click]",
      OSC508.format(files("a", "b"))
    )
    # Empty text is no key and no focus.
    assert_equal "text", OSC508.format(Tree.new(Element.new(:text, key: ""), focus: ""))
    assert_equal 'status value=""', OSC508.format(Tree.new(Element.new(:status, value: "")))
  end

  def test_counts_a_repeated_demand_for_one_update_once
    fake = Fake.new
    fake.client.feed(DEMAND)
    fake.client.publish(files("a", "x", "y"))
    fake.client.publish(files("b", "x", "y"))
    4.times { fake.client.feed(RESYNC) }
    fake.client.publish(files("a", "x", "y"))
    fake.client.publish(files("b", "x", "y"))
    assert_equal [true, false, true, false], fake.full
  end

  def test_forgets_the_ids_of_elements_that_are_gone
    compiler = OSC508::Internals::Compiler.new
    first = compiler.compile(files("kept", "0"), 2000)
    (1...6000).each { |label| compiler.compile(files("kept", label.to_s), 2000) }
    last = compiler.compile(files("kept", "0"), 2000)
    assert_equal first.nodes.keys.first(2), last.nodes.keys.first(2)
    # Its old id was forgotten along the way.
    assert_operator last.nodes.keys[2], :>, 6000
  end

  def test_clears_the_tree_until_the_next_one
    fake = Fake.new
    cleared = "\e]508;t=clear\e\\"
    fake.client.feed(DEMAND)
    fake.client.clear # there's no tree yet
    refute_includes fake.written, cleared
    fake.client.publish(files("a", "x", "y"))
    fake.client.publish(files("b", "x", "y"))
    fake.client.feed(DEMAND) # the terminal still has the old one
    fake.client.clear
    fake.client.clear
    assert_equal 1, fake.written.count(cleared)
    assert_predicate fake.client, :wanted?
    fake.client.publish(files("b", "x", "y"))
    assert_equal [true, false, true], fake.full
    fake.client.feed(IDLE)
    fake.client.clear # no one wants trees
    fake.client.suspend(timeout: 0)
    fake.client.resume
    fake.client.feed(DEMAND)
    fake.client.clear # a new session has none
    assert_equal 1, fake.written.count(cleared)
  end

  def test_inspect_leaves_out_the_tree_and_the_session_key
    fake = Fake.new
    fake.client.feed("\e[?508;1;1;4;1024;10000;7;12345;54321;33333y#{DEMAND}")
    fake.client.publish(files("a"))
    assert_equal "#<OSC508::Client supported=true wanted=true>", fake.client.inspect
  end
end
