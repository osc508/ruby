# OSC 508 for Ruby

[OSC 508](https://osc508.github.io) is a draft escape sequence protocol that
lets a terminal program describe its interface using semantics similar to ARIA
alongside each frame it draws. OSC 508 support gives assistive technology such
as screen readers access to a semantic tree representation of the UI instead of
a grid of characters.

This library adds OSC 508 support to terminal programs written in Ruby. After
each frame, give it an accessibility tree that describes what's on screen. It
sends the terminal only what changed, sends the whole tree again when the
terminal asks, and passes user actions, such as clicks, back to the program. It
needs Ruby 3.2 or later, has no dependencies, and isn't tied to a TUI framework.
It follows [draft 0.3.26 of the
spec](https://osc508.github.io/specification/0.3.26/).

```sh
gem install osc508
```

The protocol is a draft, so expect breaking changes in 0.x releases.

```ruby
require "osc508"

client = OSC508::Client.new(
  "myapp",
  $stdout,
  on_demand: -> { app.redraw },
  on_action: ->(action) { app.act(action) }
)
client.start

# For everything the program reads from the terminal:
client.feed(data)

# After each frame:
if client.wanted?
  files = OSC508::Element.new(
    :listbox,
    key: "files",
    label: "Files",
    children: [
      OSC508::Element.new(
        :option,
        key: "file:main.rb",
        label: "main.rb, modified",
        selected: true,
        pos: 1,
        size: 1,
        actions: [:click]
      )
    ]
  )
  error = client.publish(OSC508::Tree.new(files, focus: "file:main.rb"))
  log(error) if error
end

# Before handing the terminal to another program, and before exiting:
client.suspend # then client.resume
client.close
```

[examples/menu.rb](examples/menu.rb) is a whole program. The gem includes RBS
type signatures.

## Handling input

Pass everything your program reads from the terminal through `client.feed`
before you handle it yourself.

OSC 508 is two-way, so the terminal sends messages back to your program. They
arrive mixed in with key presses. The client needs to see them to know when to
send the accessibility tree, and when the user has clicked something.

`feed` returns `true` when the input was for the client, so your own input
handling can skip it:

```ruby
data = $stdin.readpartial(4096)

unless client.feed(data)
  # Not an OSC 508 message, so handle it as usual.
  handle_key(data)
end
```

Keep the terminal in raw mode for as long as the program runs, such as with
`$stdin.raw`. Otherwise, the terminal's messages can show up on the screen.

### With TTY::Reader

`TTY::Reader#read_keypress` returns each of the terminal's messages whole, so
pass what it returns to `feed`. It switches raw mode on only while it waits for a
key, so switch it on yourself too, with `IO.console.raw!`. Leave `text_actions`
off, because `TTY::Reader` splits the messages it's for.

### With RatatuiRuby

This library doesn't work with RatatuiRuby's own input yet. RatatuiRuby 1.5.2
reads the keyboard with crossterm 0.29, which stops passing on key presses when
it gets one of the terminal's messages. Don't call `client.start` in a program
that reads its input with `poll_event`.

## Opening other programs and exiting

Some programs hand the terminal over to another one for a while, such as when
lazygit opens your editor to write a commit message. Tell the client before you
do that, and again when you're back:

```ruby
client.suspend
system(editor, path)
client.resume
```

While the client is suspended, the terminal stops showing your program's
accessibility tree and stops sending it messages. Without this, a screen reader
could keep describing your program while the editor is open, and leftover OSC
508 messages could end up in the editor as if the user had typed them.

Before your program exits, call `client.close`, which does the same cleanup.

`suspend` and `close` wait for the terminal's last messages. That's usually
instant, but can take up to a second. Another thread has to keep passing input
to `client.feed` until they've finished. If your program reads its input on the
same thread, pass `timeout: 0`, and then keep reading input until
`client.drained?` is `true`.

Don't call them from a signal handler, because Ruby doesn't allow locks there.
Set a flag in the handler, and close the client from your main loop.
