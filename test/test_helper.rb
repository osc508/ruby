# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "osc508"

module OSC508
  # What the tests need of the parts that programs can't use.
  module Internals
    Capabilities = OSC508.const_get(:Wire)::Capabilities
    Demand = OSC508.const_get(:Wire)::Demand
    Idle = OSC508.const_get(:Wire)::Idle
    Compiler = OSC508.const_get(:Compiler)
    Payloads = OSC508.const_get(:Payloads)
    Scanner = OSC508.const_get(:Scanner)
    Text = OSC508.const_get(:Text)
    Wire = OSC508.const_get(:Wire)
  end
end
