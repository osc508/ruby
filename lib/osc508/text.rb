# frozen_string_literal: true

module OSC508
  # The rules on text (§12.1).
  module Text
    CONTROLS = /[\u0000-\u001f\u007f-\u009f]/
    CONTROLS_IN_LINES = /[\u0000-\u0008\u000b-\u001f\u007f-\u009f]/

    module_function

    # Replaces each control character with a space, so offsets into the text still hold, and cuts the
    # text to a number of bytes without splitting a character.
    def clean(text, limit, lines: false)
      text = utf8(text.to_s).gsub(controls(lines), " ")
      return text if text.bytesize <= limit

      "#{text.byteslice(0, limit - "…".bytesize).scrub("")}…"
    end

    # Text for the program to put in an element, without control characters that nobody could have typed
    # into it.
    def typed(text, lines)
      text.gsub(controls(lines), "")
    end

    def controls(lines)
      lines ? CONTROLS_IN_LINES : CONTROLS
    end

    # The text in UTF-8, with U+FFFD in place of what isn't text. File names and input from other programs
    # can be in any encoding, and a string with no encoding is most likely UTF-8.
    def utf8(text)
      return text.scrub("\ufffd") if text.encoding == Encoding::UTF_8
      return text.dup.force_encoding(Encoding::UTF_8).scrub("\ufffd") if text.encoding == Encoding::BINARY

      text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace, replace: "\ufffd")
    rescue EncodingError
      text.dup.force_encoding(Encoding::UTF_8).scrub("\ufffd")
    end
  end
end
