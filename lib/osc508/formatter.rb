# frozen_string_literal: true

require "json"

module OSC508
  # Writes trees out for tests.
  module Formatter
    STATES = %i[busy disabled required invalid secret multiselectable readonly].freeze

    module_function

    def format(tree)
      lines(tree.root, "", tree.focus.to_s).join("\n")
    end

    def lines(element, indent, focus)
      line = parts(element)
      line << "*" if !focus.empty? && element.key.to_s == focus
      [indent + line.join(" "), *element.children.flat_map { |child| lines(child, "#{indent}  ", focus) }]
    end

    def parts(element)
      node = Compiler.wire(element)
      value = element.secret && !element.value.nil? ? "" : node[:value]
      actions = [*node[:actions], *node[:custom_actions]&.map { |action| action[:label] }]
      [
        node[:role],
        (JSON.generate(node[:label]) if node[:label]),
        ("value=#{JSON.generate(value)}" if value),
        ("placeholder=#{JSON.generate(node[:placeholder])}" if node[:placeholder]),
        ("(#{node[:description]})" if node[:description]),
        ("selected" if node[:selected]),
        ("checked=#{node[:checked]}" unless node[:checked].nil?),
        ("pressed=#{node[:pressed]}" unless node[:pressed].nil?),
        ((node[:expanded] ? "expanded" : "collapsed") unless node[:expanded].nil?),
        ("has_popup=#{node[:has_popup]}" if node[:has_popup]),
        ("orientation=#{node[:orientation]}" if node[:orientation]),
        *STATES.select { |state| node[state] },
        ("level=#{node[:level]}" if node[:level]),
        ("num=#{number(node[:num])}" if node[:num]),
        ("#{node[:pos]}/#{node[:size] || "?"}" if node[:pos]),
        ("caret=#{node[:selection][:focus]}" if node[:selection]),
        ("[#{actions.join(", ")}]" unless actions.empty?)
      ].compact
    end

    # 42.0 as 42, as in the other languages.
    def number(num)
      (num % 1).zero? ? num.to_i : num
    end
  end
end
