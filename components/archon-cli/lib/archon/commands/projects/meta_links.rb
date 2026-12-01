require 'pathname'

module Archon
  module Projects
    extend self
    # An owner's meta repository may hold a root/ folder whose top-level entries belong in the owner folder.
    META_REPOSITORY = '.meta'
    META_ROOT = 'root'

    # Lists the changes that bring every owner folder's links in line with its meta repository.
    def meta_link_changes(root)
      owner_folders(root).flat_map { |owner| owner_meta_link_changes(owner) }
    end

    def owner_meta_link_changes(owner)
      meta_root = File.join(owner[:path], META_REPOSITORY, META_ROOT)
      entries = File.directory?(meta_root) ? Dir.children(meta_root) : []
      plan_meta_links(owner, entries, meta_link_occupants(owner[:path], entries))
    rescue StandardError => error
      [{ type: :error, owner: owner[:name], message: "Could not inspect #{owner[:path]}: #{error.message}" }]
    end

    # Every link in the owner folder, and anything else that has the name of an entry.
    def meta_link_occupants(owner_path, entries)
      Dir.children(owner_path).each_with_object({}) do |name, occupants|
        path = File.join(owner_path, name)
        if File.symlink?(path)
          target = File.readlink(path)
          occupants[name] = { target: target, owned: meta_link_owned?(owner_path, target) }
        elsif entries.include?(name)
          occupants[name] = { owned: false }
        end
      end
    end

    # A link is Archon's when its target, resolved without following links, lies inside <owner>/.meta/root/.
    def meta_link_owned?(owner_path, target)
      meta_root = Pathname.new(owner_path).join(META_REPOSITORY, META_ROOT).cleanpath
      resolved = Pathname.new(owner_path).join(target).cleanpath
      resolved.to_s.start_with?("#{meta_root}/")
    end

    def plan_meta_links(owner, entries, occupants)
      changes = entries.sort.filter_map do |name|
        target = File.join(META_REPOSITORY, META_ROOT, name)
        occupant = occupants[name]
        change = { owner: owner[:name], path: File.join(owner[:path], name), name: name, target: target }
        if occupant.nil?
          change.merge(type: :link)
        elsif occupant[:target] == target
          nil
        elsif occupant[:owned]
          change.merge(type: :repair, previous: occupant[:target])
        else
          change.merge(type: :blocked)
        end
      end
      removals = occupants.select { |name, occupant| occupant[:owned] && !entries.include?(name) }.sort.map do |name, occupant|
        { type: :remove, owner: owner[:name], path: File.join(owner[:path], name), name: name, previous: occupant[:target] }
      end
      changes + removals
    end

    def apply_meta_link_changes(changes, dry_run:)
      problems = changes.select { |change| %i[blocked error].include?(change[:type]) }
      edits = changes - problems
      if dry_run
        unless edits.empty?
          puts 'Dry run; the following links would change:'
          edits.each { |change| puts "  #{meta_link_description(change, dry_run: true)}" }
        end
        failures = 0
      else
        failures = edits.count { |change| !apply_meta_link_change(change) }
      end
      problems.each { |change| warn meta_link_problem(change) }
      problems.empty? && failures.zero? ? 0 : 1
    end

    def apply_meta_link_change(change)
      if change[:type] == :link
        File.symlink(change[:target], change[:path])
      else
        # Replace or remove only the link that was inspected; anything that replaced it in the meantime stays.
        unless File.symlink?(change[:path]) && File.readlink(change[:path]) == change[:previous]
          raise 'it changed while links were being updated'
        end
        change[:type] == :remove ? File.unlink(change[:path]) : replace_meta_link(change)
      end
      puts meta_link_description(change, dry_run: false)
      true
    rescue StandardError => error
      warn "Could not #{change[:type]} #{meta_link_name(change)}: #{error.message}"
      false
    end

    # Renaming a new link over the old one keeps the entry present throughout, even when the repair fails.
    def replace_meta_link(change)
      temporary = File.join(File.dirname(change[:path]), ".#{change[:name]}.archon-link")
      File.symlink(change[:target], temporary)
      begin
        File.rename(temporary, change[:path])
      rescue StandardError
        File.unlink(temporary)
        raise
      end
    end

    def meta_link_description(change, dry_run:)
      verb = dry_run ? change[:type].to_s : { link: 'Linked', repair: 'Repaired', remove: 'Removed link' }.fetch(change[:type])
      change[:type] == :remove ? "#{verb} #{meta_link_name(change)}" : "#{verb} #{meta_link_name(change)} -> #{change[:target]}"
    end

    def meta_link_problem(change)
      return change[:message] if change[:type] == :error
      "Not linked #{meta_link_name(change)}: #{change[:path]} already exists and is not a link into " \
        "#{File.join(META_REPOSITORY, META_ROOT)}/. Move it away to link it."
    end

    def meta_link_name(change)
      "#{change[:owner]}/#{change[:name]}"
    end

    def link_meta_roots(root, dry_run:)
      changes = meta_link_changes(root)
      if changes.empty?
        puts 'Owner folder links are up to date.'
        return 0
      end
      apply_meta_link_changes(changes, dry_run: dry_run)
    end
  end
end
