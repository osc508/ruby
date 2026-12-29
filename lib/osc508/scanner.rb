# frozen_string_literal: true

module OSC508
  # Finds CSI and OSC sequences in input that arrives in pieces.
  class Scanner
    # The longest input sequence worth keeping: a set_value with the longest value there can be, escaped
    # and in base64.
    MAX_INBOUND = 6 * 16 * 1024 * 4 / 3 + 256

    START = /\e(?:[\[\]]|\z)/n
    WHOLE = /\G(?:\e\[[\x20-\x3f]*[^\x20-\x3f]|\e\][^\a\e]*(?:\a|\e\\|\e(?=[^\\])))/n
    private_constant :START, :WHOLE

    def initialize
      # The start of a sequence that the input hasn't finished yet.
      @partial = "".b
    end

    # The sequences that end in the input, and whether the input was nothing but whole ones of the
    # protocol's.
    def scan(data)
      # Bytes, because the input can be cut in the middle of a character, or not be text at all.
      text = @partial + data.b
      # How far the new input is the protocol's own.
      covered = @partial.bytesize
      @partial = "".b
      sequences = []
      at = 0
      while (at = text.index(START, at))
        whole = text.match(WHOLE, at)&.[](0)
        unless whole
          @partial = text.byteslice(at..) if text.bytesize - at <= MAX_INBOUND
          break
        end
        ends = at + whole.bytesize
        if whole.end_with?("\e")
          # An escape cuts a sequence short, and may start the next.
          at = ends - 1
          next
        end
        covered = ends if at == covered && Wire.own?(whole)
        at = ends
        sequences << whole
      end
      [sequences, !data.empty? && covered == text.bytesize]
    end
  end
end
