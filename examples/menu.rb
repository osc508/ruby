# frozen_string_literal: true

# A menu that describes itself with OSC 508, and needs nothing but Ruby. From a checkout, run it with
#
#     ruby -Ilib examples/menu.rb

require "io/console"
require "osc508"

class Menu
  ITEMS = %w[Apples Bananas Cherries Dates].freeze
  KEYS = /\e\[[\x20-\x3f]*[^\x20-\x3f]|./mn

  def initialize
    @current = 0
    @client = OSC508::Client.new(
      "menu",
      $stdout,
      on_demand: method(:publish),
      on_action: method(:act),
      # `feed` gets everything that's typed, and `press` ignores what it doesn't know.
      text_actions: true
    )
  end

  def run
    $stdin.raw do
      print "\e[?1049h"
      @client.start
      draw
      loop do
        input = $stdin.readpartial(4096)
        next if @client.feed(input)
        break if input.scan(KEYS).any? { |key| press(key) == :quit }

        draw
      end
    ensure
      finish
      print "\e[?1049l"
    end
  end

  private

  def press(key)
    case key
    when "q", "\x03" then :quit
    when "\e[A" then @current = [@current - 1, 0].max
    when "\e[B" then @current = [@current + 1, ITEMS.size - 1].min
    end
  end

  def act(action)
    @current = ITEMS.index(action.key)
    draw
  end

  def draw
    print "\e[H\e[2JFruit"
    ITEMS.each_with_index do |item, i|
      print "\e[#{i + 2};3H#{"\e[7m" if i == @current}#{item}\e[m"
    end
    # Without OSC 508, a screen reader follows the cursor.
    print "\e[#{@current + 2};3H"
    $stdout.flush
    publish
  end

  # Describes what `draw` drew.
  def publish
    return unless @client.wanted?

    options = ITEMS.each_with_index.map do |item, i|
      OSC508::Element.new(
        :option,
        key: item,
        label: item,
        selected: i == @current,
        pos: i + 1,
        size: ITEMS.size,
        actions: [:click],
        bounds: OSC508::Bounds.new(2, i + 1, item.length, 1)
      )
    end
    list = OSC508::Element.new(:listbox, key: "fruit", label: "Fruit", children: options)
    @client.publish(OSC508::Tree.new(list, focus: ITEMS[@current]))
  end

  # This is the thread that reads the input, so it can't wait for the terminal's last messages inside
  # `close`.
  def finish
    @client.close(timeout: 0)
    @client.feed($stdin.readpartial(4096)) until @client.drained? || !$stdin.wait_readable(1)
  end
end

Menu.new.run
