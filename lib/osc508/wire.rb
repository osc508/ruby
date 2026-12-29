# frozen_string_literal: true

require "json"

module OSC508
  # The protocol's escape sequences. The terminal's are binary strings here, because they're found among
  # input that can be anything.
  module Wire
    # Asks whether the terminal supports the protocol (§6.1).
    QUERY = "\e[?2508$p"
    # A question every terminal answers, so that no answer to the one before it means no (§6.1), and its
    # answer to this one comes last (§6.6).
    FENCE = "\e[c"
    DISABLE = "\e[?2508l"

    # The actions terminals send as numbers, from 1 (§9.1).
    NUMERIC_ACTIONS = %i[
      click focus expand collapse increment decrement scroll_into_view scroll_up scroll_down
      show_context_menu dismiss custom
    ].freeze

    # What the terminal can take (§5.1), in bytes. The defaults are what every terminal has to accept.
    # `key` is what the terminal wants back in every sequence, to tell the program from text that is only
    # printed (§6.2). Never log it. Terminals from before draft 0.3.25 have none.
    Capabilities = Data.define(:chunk, :message, :nodes, :key) do
      def initialize(chunk: 4 * 1024, message: 256 * 1024, nodes: 2000, key: nil)
        super
      end
    end
    # `resync` is whether the terminal rejected an update, rather than a consumer starting to want trees
    # (§5).
    Demand = Data.define(:resync)
    Idle = Data.define
    # `details` are the other fields of the `Action` it becomes.
    NodeAction = Data.define(:node, :name, :details)

    MODE_REPORT = /\A\e\[\?2508;([0-9]{1,9})\$y\z/n
    DEVICE_ATTRIBUTES = /\A\e\[\?[0-9;]*c\z/n
    MESSAGE = /\A\e\[\?508;([0-9;]*)y\z/n
    TEXT_MESSAGE = /\A\e\]508;/n
    private_constant :MODE_REPORT, :DEVICE_ATTRIBUTES, :MESSAGE, :TEXT_MESSAGE

    module_function

    # Starts a session. The action modes are reset by the first, so they come after it (§6.2).
    def enable(actions:, text_actions:)
      "\e[?2508h#{"\e[?2509h" if actions}#{"\e[?2510h" if text_actions}"
    end

    # Says that there's no tree right now (§4).
    def clear(key)
      "\e]508;#{with_key("t=clear", key)}\e\\"
    end

    # A sequence's parameters with the session key, if there is one (§6.2).
    def with_key(params, key)
      key ? "#{params}:k=#{key}" : params
    end

    # A message as escape sequences no longer than the terminal takes (§3.3), each with the session key.
    # `group` is different for each message.
    def to_sequences(params, payload, group, limits)
      params = with_key(params, limits.key)
      data = [payload].pack("m0").delete("=")
      wrap = ->(extra, piece) { "\e]508;#{params}#{extra};#{piece}\e\\" }

      whole = wrap.call("", data)
      return [whole] if whole.bytesize <= limits.chunk

      room = limits.chunk - wrap.call(":i=#{group}:n=99999:m=1", "").bytesize
      last = (data.bytesize - 1) / room
      (0..last).map do |n|
        wrap.call(":i=#{group}:n=#{n}#{":m=1" if n < last}", data.byteslice(n * room, room))
      end
    end

    # Reads a report on DEC private mode 2508: 1 and 2 mean the terminal speaks the protocol (§5).
    def mode_report(sequence)
      sequence[MODE_REPORT, 1]&.to_i
    end

    def device_attributes?(sequence)
      DEVICE_ATTRIBUTES.match?(sequence)
    end

    # Whether a sequence is the protocol's, whatever revision it's from.
    def own?(sequence)
      TEXT_MESSAGE.match?(sequence) || MESSAGE.match?(sequence) || MODE_REPORT.match?(sequence)
    end

    # Reads one of the terminal's messages (§5, §9.3). Nil if it isn't one that this version knows.
    def read(sequence)
      return text_action(sequence) if TEXT_MESSAGE.match?(sequence)

      numbers = sequence[MESSAGE, 1]
      return unless numbers

      # An empty parameter is 0 (§5), and no number that means anything is longer than 10 digits.
      kind, *p = numbers.split(";", -1).map { |digits| digits[0, 12].to_i }
      case kind
      when 1 then capabilities(p) if p.size >= 5
      when 2 then Demand.new(resync: p.first == 1)
      when 3 then Idle.new
      when 4 then numeric_action(p) if p.size >= 3
      end
    end

    def capabilities(numbers)
      least = Capabilities.new
      _, chunk, message, nodes, = numbers
      Capabilities.new(
        chunk: [least.chunk, chunk * 1024].max,
        message: [least.message, message * 1024].max,
        nodes: [least.nodes, nodes].max,
        key: session_key(numbers.drop(5))
      )
    end

    # The key at the start of `numbers`, if all of it is there and in range (§6.2).
    def session_key(numbers)
      key = numbers.first(3)
      key.join(".") if key.size == 3 && key.all? { |number| number.between?(1, 65_535) }
    end

    def numeric_action(numbers)
      high, low, code, custom_id = numbers
      # Each half of the id is 16 bits, and no node has the id 0.
      return if high > 0xffff || low > 0xffff || (high + low).zero?
      return unless code.between?(1, NUMERIC_ACTIONS.size)

      node = high * 65_536 + low
      name = NUMERIC_ACTIONS[code - 1]
      return NodeAction.new(node, name, {}) unless name == :custom

      NodeAction.new(node, name, { custom_id: custom_id }) if custom_id&.between?(1, 65_535)
    end

    # Reads a text action. It has to come in one piece, as every known terminal sends it.
    def text_action(sequence)
      params, _, payload = sequence.sub(TEXT_MESSAGE, "").sub(/(?:\a|\e\\)\z/n, "").partition(";")
      pairs = params.split(":").filter_map { |pair| pair.split("=", 2) if pair.include?("=") }.to_h
      node = pairs.fetch("node", "")
      return unless pairs["t"] == "action" && /\A[0-9]{1,10}\z/.match?(node)

      node = node.to_i
      return unless node.between?(1, 0xffffffff)
      # Only the first chunk and the last at once is all of them (§3.3).
      return if pairs.fetch("n", "0") != "0" || pairs["m"] == "1"

      data = decode(payload)
      return unless data.is_a?(Hash)

      case pairs["do"]
      when "set_value" then set_value(node, data)
      when "set_selection" then set_selection(node, data)
      end
    end

    # The JSON in a payload, or nil if there's none in it.
    def decode(payload)
      payload = payload.sub(/=+\z/, "")
      payload += "=" * (-payload.bytesize % 4)
      json = payload.unpack1("m0").force_encoding(Encoding::UTF_8)
      JSON.parse(json) if json.valid_encoding?
    rescue ArgumentError, JSON::ParserError
      nil
    end

    def set_value(node, data)
      value = data["value"]
      if value.is_a?(String)
        # Half a surrogate pair isn't text.
        return value.valid_encoding? ? NodeAction.new(node, :set_value, { value: value }) : nil
      end

      num = number(data["num"])
      NodeAction.new(node, :set_value, { num: num }) if num
    end

    def set_selection(node, data)
      anchor = offset(data["anchor"])
      focus = offset(data["focus"])
      return unless anchor && focus

      NodeAction.new(node, :set_selection, { selection: Selection.new(anchor: anchor, focus: focus) })
    end

    # A number that a double can hold.
    def number(value)
      value if value.is_a?(Numeric) && value.to_f.finite?
    end

    # A whole number from 0, however it's written: 2.0 is one, and 1.5 isn't (§8.6).
    def offset(value)
      value = number(value)
      value.to_i if value && value >= 0 && (value % 1).zero?
    end
  end
end
