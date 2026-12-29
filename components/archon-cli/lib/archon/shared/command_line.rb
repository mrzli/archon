module Archon
  # Routes, validates, documents, and completes commands from a declarative
  # description. A description is a node Hash:
  #
  #   name:       the word that selects the node.
  #   aliases:    other words that select it, such as a short form. Aliases that
  #               start with '-' are left out of command listings.
  #   summary:    the node's line in its parent's command listing. A command without
  #               one is not listed.
  #   hidden:     true leaves the node out of listings, completions, and help targets.
  #   help:       the node's own help: usage (lines), description and notes
  #               (paragraphs before and after the generated sections), and
  #               help_option (the summary of a listed -h, --help option). A node
  #               without help shows its nearest ancestor's.
  #   errors:     usage error templates: missing (a group got no word), unknown
  #               (%<word>s is not a subcommand), and arguments (a command's words
  #               are invalid: %<first>s, %<all>s, and the command's %<name>s).
  #               %<help>s places the help text. A node without a template uses its
  #               nearest ancestor's.
  #   commands:   subcommands, which make the node a group. A group shows its help
  #               when HELP_WORDS holds its only word. A group with run performs it
  #               when it gets no word.
  #   kind:       :help makes the node show help for its parent; with target: true it
  #               takes one visible sibling and shows that sibling's help instead.
  #   options:    a command's options: names, summary, and for an option that takes a
  #               value its value placeholder and allowed values. Each may appear once.
  #   help_words: words that show a command's help when they are its only word.
  #   entry:      ->(arguments, context) takes over the words after the node, unparsed,
  #               when the node is reached from an ancestor.
  #   run:        ->(options, context) performs a command reached by routing.
  #
  # Absent lists are empty. Parsed options are keyed by each option's last name.
  module CommandLine
    extend self

    HELP_WORDS = %w[help -h --help].freeze
    HELP_FLAGS = %w[-h --help].freeze

    # The names of the visible commands, for usage and error text that lists them.
    def command_names(commands)
      commands.reject { |command| command[:hidden] }.map { |command| command.fetch(:name) }
    end

    # Prints help or a usage error, hands over to an entry, or runs the command.
    def run(start, arguments, context)
      result = resolve(start, arguments)
      status = report(result)
      return status if status
      return result.fetch(:node).fetch(:entry).call(result.fetch(:arguments), context) if result.key?(:arguments)
      result.fetch(:node).fetch(:run).call(result.fetch(:options), context)
    end

    # Prints a help or usage error result and returns its exit status, or returns nil.
    def report(result)
      if result.key?(:output)
        puts result[:output]
        0
      elsif result.key?(:error)
        warn result[:error]
        2
      end
    end

    # Returns { output: } for help, { error: } for a usage error, { node:, arguments: }
    # for a descendant entry, or { node:, options: } for a command.
    def resolve(start, arguments)
      path = [start]
      words = arguments
      loop do
        node = path.last
        return { node: node, arguments: words } if node[:entry] && path.length > 1
        break unless node[:commands]
        break if words.empty? && node[:run]
        return { output: help_text(help_owner(path)) } if words.length == 1 && HELP_WORDS.include?(words.first)
        return usage_error(path, :missing) if words.empty?
        child = find_child(node, words.first)
        return usage_error(path, :unknown, word: words.first) unless child
        return resolve_help(path, child, words.drop(1)) if child[:kind] == :help
        path += [child]
        words = words.drop(1)
      end
      node = path.last
      return { output: help_text(help_owner(path)) } if words.length == 1 && node.fetch(:help_words, []).include?(words.first)
      options = parse_options(node.fetch(:options, []), words)
      return { node: node, options: options } if options
      usage_error(path, :arguments, first: words.first, all: words.join(' '), name: node.fetch(:name))
    end

    def help_text(node)
      help = node.fetch(:help)
      sections = ["Usage: #{help.fetch(:usage).join("\n       ")}"]
      sections << help[:description] if help[:description]
      commands = command_rows(node, '')
      sections << "Commands:\n#{table(commands)}" unless commands.empty?
      options = option_specs(node).map { |option| [option_label(option), option.fetch(:summary)] }
      options << [HELP_FLAGS.join(', '), help[:help_option]] if help[:help_option]
      sections << "Options:\n#{table(options)}" unless options.empty?
      sections << help[:notes] if help[:notes]
      sections.join("\n\n")
    end

    # The whole choices for the last word, which is the text before the cursor.
    # Words that start with '-' are offered only once the last word does.
    def completions(start, words)
      return [] if words.empty?
      current = words.last
      candidates(start, words[0...-1]).uniq.select do |choice|
        choice.start_with?(current) && (current.start_with?('-') || !choice.start_with?('-'))
      end
    end

    # Prints completions in the shell completion format; nothing and 1 when there are none.
    def print_completions(start, words)
      choices = completions(start, words)
      return 1 if choices.empty?
      puts 'words', choices
      0
    end

    private

    def find_child(node, word)
      node.fetch(:commands).find { |child| child_words(child).include?(word) }
    end

    def visible_children(node)
      node.fetch(:commands).reject { |child| child[:hidden] }
    end

    def resolve_help(path, help_node, words)
      help_path = path + [help_node]
      return { output: help_text(help_owner(path)) } if words.empty?
      if help_node[:target] && words.length == 1
        target = visible_children(path.last).find { |child| child_words(child).include?(words.first) }
        return { output: help_text(help_owner(path + [target])) } if target
        return usage_error(help_path, :unknown, word: words.first)
      end
      extra = help_node[:target] ? words.drop(1) : words
      usage_error(help_path, :arguments, first: extra.first, all: extra.join(' '), name: help_node.fetch(:name))
    end

    def help_owner(path)
      path.reverse.find { |node| node[:help] } || raise(KeyError, "No help for #{path.last.fetch(:name)}")
    end

    def usage_error(path, kind, values = {})
      template = path.reverse.find { |node| node.dig(:errors, kind) }&.dig(:errors, kind)
      raise KeyError, "No #{kind} usage error for #{path.last.fetch(:name)}" unless template
      { error: format(template, help: help_text(help_owner(path)), **values) }
    end

    def parse_options(specs, words)
      options = {}
      index = 0
      while index < words.length
        spec = specs.find { |candidate| candidate.fetch(:names).include?(words[index]) }
        return nil if spec.nil? || options.key?(spec.fetch(:names).last)
        if spec[:values]
          value = words[index + 1]
          return nil unless spec[:values].include?(value)
          options[spec.fetch(:names).last] = value
          index += 2
        else
          options[spec.fetch(:names).last] = true
          index += 1
        end
      end
      options
    end

    # Lists children with their own help as one line each, and expands the others,
    # whose help is this node's, into their commands.
    def command_rows(node, prefix)
      return [] unless node[:commands]
      visible_children(node).flat_map do |child|
        if child[:commands] && !child[:help]
          command_rows(child, "#{prefix}#{child.fetch(:name)} ")
        elsif child[:summary]
          shown = child.fetch(:aliases, []).reject { |word| word.start_with?('-') }
          [["#{prefix}#{child.fetch(:name)}#{shown.empty? ? '' : " (#{shown.join(', ')})"}", child[:summary]]]
        else
          []
        end
      end
    end

    # The options of the node and of the descendants whose help is this node's.
    def option_specs(node)
      inherited = node[:commands] ? visible_children(node).reject { |child| child[:help] || child[:kind] } : []
      (node.fetch(:options, []) + inherited.flat_map { |child| option_specs(child) }).uniq
    end

    def option_label(option)
      [option.fetch(:names).join(', '), option[:value]].compact.join(' ')
    end

    def table(rows)
      width = rows.map { |label, _| label.length }.max + 2
      rows.map do |label, summary|
        first, *rest = summary.lines(chomp: true)
        ["  #{label.ljust(width)}#{first}", *rest.map { |line| "#{' ' * (width + 2)}#{line}" }].join("\n")
      end.join("\n")
    end

    def candidates(node, typed)
      return option_candidates(node, typed) unless node[:commands]
      return visible_children(node).flat_map { |child| child_words(child) } + HELP_WORDS if typed.empty?
      child = find_child(node, typed.first)
      return [] unless child
      if child[:kind] == :help
        return child[:target] && typed.length == 1 ? visible_children(node).flat_map { |sibling| child_words(sibling) } : []
      end
      candidates(child, typed.drop(1))
    end

    def child_words(child)
      [child.fetch(:name), *child.fetch(:aliases, [])]
    end

    def option_candidates(node, typed)
      specs = node.fetch(:options, [])
      used = []
      index = 0
      while index < typed.length
        spec = specs.find { |candidate| candidate.fetch(:names).include?(typed[index]) }
        return [] if spec.nil? || used.include?(spec)
        used << spec
        if spec[:values]
          return spec[:values] if index + 1 == typed.length
          return [] unless spec[:values].include?(typed[index + 1])
          index += 2
        else
          index += 1
        end
      end
      (specs - used).flat_map { |spec| spec.fetch(:names) } + (typed.empty? ? node.fetch(:help_words, []) : [])
    end
  end
end
