# frozen_string_literal: true

require "monitor"

module OSC508
  # A program's side of a session.
  #
  # Every method can be called from any thread, but only `wanted?` from a signal handler. Callbacks run on
  # the thread that called `feed`.
  class Client
    # How many times the terminal can lose its place among incremental updates before the rest of the
    # session is full ones (§8.4).
    RESYNCS_BEFORE_FULL = 3
    private_constant :RESYNCS_BEFORE_FULL

    # `name`::
    #   The program's display name.
    # `output`::
    #   The terminal, such as `$stdout`, or anything else with a `write` method. Each call writes one or
    #   more whole sequences, and has to stay whole among the program's own output. Other output can go
    #   between calls. If it has a `flush` method, that's called after each message.
    # `on_demand`::
    #   Called when the terminal starts wanting trees, or needs a whole one again. Draw a frame and publish
    #   its tree.
    # `on_action`::
    #   Called with an `Action` when a consumer acts on an element. Without it, the terminal isn't told
    #   that actions are welcome.
    # `text_actions`::
    #   Whether OSC sequences in the program's input reach `feed`, and its own input parser doesn't take
    #   them for typing. If not, text actions aren't asked for (§9.3).
    def initialize(name, output = $stdout, on_demand: nil, on_action: nil, text_actions: false)
      @name = name
      @output = output
      @on_demand = on_demand
      @on_action = on_action
      @text_actions = text_actions
      # Guards everything below.
      @lock = Monitor.new
      # Says when `@fences` goes down.
      @answered = @lock.new_cond
      @compiler = Compiler.new
      @scanner = Scanner.new
      @asked = false
      @supported = nil
      # The terminal only seemed to say no, by answering a fence first.
      @assumed = false
      # Answers to fences that are still to come.
      @fences = 0
      @suspended = false
      @closed = false
      @seq = 0
      # The last message's (§3.3).
      @group = 0
      forget
    end

    # Whether the terminal supports the protocol, or nil if it hasn't answered yet.
    def supported?
      @supported
    end

    # Whether anything is reading trees. It's cheap, so check it before building one.
    def wanted?
      @wanted
    end

    # Whether the terminal has answered everything it was asked. After `suspend` or `close`, that means
    # that nothing it sent can reach whatever reads the terminal next.
    def drained?
      @fences.zero?
    end

    # Asks the terminal whether it supports the protocol. The answer comes in through `feed`, and starts
    # the session.
    def start
      @lock.synchronize do
        unless @asked || @closed
          @asked = true
          fence(Wire::QUERY)
        end
      end
      nil
    end

    # Takes the program's input, which can be split anywhere, and looks for the terminal's messages in it.
    # It returns whether the input was nothing but whole messages of the protocol's, so that a program that
    # passes one sequence at a time can drop those. Others are safe to skip.
    def feed(data)
      callbacks = []
      own = @lock.synchronize do
        sequences, own = @scanner.scan(data)
        sequences.each do |sequence|
          callback = receive(sequence)
          callbacks << callback if callback
        end
        own
      end
      # Without the lock, so that a callback can wait for another thread that uses the client.
      callbacks.each(&:call)
      own
    end

    # Sends what has changed since the last tree. It does nothing if nothing has, or if no one wants trees.
    #
    # If the tree can't be sent, it returns the reason, a `TreeError`, and the terminal still has the last
    # one that could. It doesn't raise it, because that would stop the program only for the people whose
    # assistive technology reads the tree.
    def publish(tree)
      @lock.synchronize do
        send_tree(tree) if @wanted
        nil
      rescue TreeError => e
        e
      end
    end

    # Says that there's no tree right now, such as on a screen the program can't describe yet (§4).
    # Consumers go back to the terminal's text, and the session goes on, so publish a tree again when there
    # is one. It does nothing if the terminal has no tree, or if no one wants trees.
    def clear
      @lock.synchronize do
        if @wanted && @shown
          write(Wire.clear(@limits.key))
          @sent = nil
          @shown = false
          @since_full = 0
        end
      end
      nil
    end

    # Asks for something to be said that isn't on screen as an element, such as "Copied to clipboard" (§4).
    # Where it is on screen, use a `:status` element. `priority` is how soon it's spoken: `:polite`, once the
    # screen reader has finished speaking, or `:assertive`, right away. It does nothing if no one wants trees.
    def announce(text, priority: :polite)
      @lock.synchronize do
        send_message("t=announce", Payloads.announcement(text, priority)) if @wanted
      end
      nil
    end

    # Ends the session before the program hands the terminal to another, such as an editor, or stops itself
    # (§6.4).
    #
    # It waits until the terminal has sent its last messages for the session, for up to `timeout` seconds,
    # and returns whether it has (§6.6). Another thread has to keep passing input to `feed` until then. A
    # program that reads its input on this thread can pass a `timeout` of 0, and then read input until
    # `drained?` is true.
    def suspend(timeout: 1)
      @lock.synchronize do
        finish unless @suspended || @closed
        @suspended = true
        drain(timeout)
      end
    end

    # Starts a session again after `suspend`.
    def resume
      @lock.synchronize do
        if @suspended && !@closed
          @suspended = false
          enable if @supported
        end
      end
      nil
    end

    # Ends the session for good. It waits like `suspend` does.
    def close(timeout: 1)
      @lock.synchronize do
        finish unless @suspended || @closed
        @closed = true
        drain(timeout)
      end
    end

    # Leaves out the tree and the session key, because this ends up in logs and error messages (§12.4).
    def inspect
      "#<#{self.class} supported=#{@supported.inspect} wanted=#{@wanted}>"
    end

    private

    # Handles a sequence, and returns what to call once the lock is free.
    def receive(sequence)
      return receive_device_attributes if Wire.device_attributes?(sequence)

      report = Wire.mode_report(sequence)
      return receive_mode_report(report) if report
      return if !@supported || @closed || @suspended

      case event = Wire.read(sequence)
      when Wire::Capabilities
        @limits = event
        nil
      when Wire::Demand
        # Only a terminal that rejected an incremental update counts against them, not a consumer attaching
        # (§8.4).
        @resyncs += 1 if event.resync && @wanted && @since_full.positive?
        # The terminal can ask again about the same one, which counts once.
        @since_full = 0
        @sent = nil
        @wanted = true
        @on_demand
      when Wire::Idle
        @wanted = false
        @sent = nil
      when Wire::NodeAction
        act(event)
      end
    end

    def receive_device_attributes
      if @fences.positive?
        @fences -= 1
        @answered.broadcast
      end
      if @asked && @supported.nil?
        @assumed = true
        @supported = false
      end
      nil
    end

    def receive_mode_report(report)
      supported = [1, 2].include?(report)
      if supported && @supported == false && @assumed
        # The answer that seemed to mean no was to someone else's question, so the one to this client's is
        # to come.
        @supported = nil
        @fences += 1
      end
      @assumed = false
      if @asked && @supported.nil?
        @supported = supported
        enable if supported && !@suspended && !@closed
      end
      nil
    end

    def act(event)
      # Terminals aren't meant to send actions the element didn't list, so one that does isn't listened to.
      placed = @sent&.placed&.[](event.node)
      on_action = @on_action
      return unless placed && on_action

      details = event.details
      if event.name == :custom
        return unless placed.custom.include?(details[:custom_id])
      elsif !placed.actions.include?(event.name)
        return
      end
      details = { **details, value: Text.typed(details[:value], placed.lines) } if details[:value]
      action = Action.new(key: placed.key, name: event.name, **details)
      -> { on_action.call(action) }
    end

    def send_tree(tree)
      after = @compiler.compile(tree, @limits.nodes)
      update = nil
      if @sent
        changed, everything = Payloads.changes(@sent, after, @seq + 1)
        return unless changed

        update = changed unless everything || @resyncs >= RESYNCS_BEFORE_FULL
      end
      full = update.nil?
      update ||= Payloads.full_update(after, @name, @seq + 1)
      raise TreeError, :too_large if update.bytesize > @limits.message

      send_message(full ? "t=update:f=1" : "t=update", update)
      @seq += 1
      @sent = after
      @shown = true
      @since_full = full ? 0 : @since_full + 1
    end

    def send_message(params, payload)
      @group = (@group + 1) % 0x80000000
      write(*Wire.to_sequences(params, payload, @group, @limits))
    end

    def write(*sequences)
      sequences.each { |sequence| @output.write(sequence) }
      # Ruby keeps what's written to a terminal until there's a line break.
      @output.flush if @output.respond_to?(:flush)
    end

    def enable
      actions = !@on_action.nil?
      write(Wire.enable(actions: actions, text_actions: actions && @text_actions))
    end

    # Resets the mode, and forgets the session, because the terminal does too.
    def finish
      forget
      fence(Wire::DISABLE) if @supported
    end

    def forget
      @limits = Wire::Capabilities.new
      @wanted = false
      # The tree the terminal has, or nil if it needs a full one.
      @sent = nil
      # The terminal may have a tree, even if it needs a full one.
      @shown = false
      # Incremental updates since the last full one.
      @since_full = 0
      @resyncs = 0
    end

    # Sends a message and then something that every terminal answers.
    def fence(message)
      @fences += 1
      write(message + Wire::FENCE)
    end

    def drain(timeout)
      ends = timeout && now + timeout
      until drained?
        left = ends && ends - now
        return false if left && left <= 0

        @answered.wait(left)
      end
      true
    end

    def now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
