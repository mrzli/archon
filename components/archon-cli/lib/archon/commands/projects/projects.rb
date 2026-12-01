require_relative 'command'
require_relative 'github_inventory'
require_relative 'meta_links'
require_relative 'refresh_list'
require_relative 'secrets/secrets'
require_relative 'sync_workflow'
require_relative 'destructive_workflows'

module Archon
  module Projects
    def run_projects(arguments, home: Dir.home, root: nil, data_home: ENV['XDG_DATA_HOME'])
      required_root = File.expand_path('projects/personal', home)
      CommandLine.run(COMMAND, arguments, { home: home, data_home: data_home,
                                            root: File.expand_path(root || required_root), required_root: required_root })
    rescue StandardError => error
      warn "Unexpected error: #{error.message}"
      1
    end

    def show_status(root, fetch:)
      repositories = local_repositories(root)
      if repositories.empty?
        puts empty_message(root)
        return 0
      end
      statuses = inspect_repositories(repositories, fetch, method(:repository_name))
      print_statuses(statuses)
      statuses.any? { |status| status[:error] || !status[:warnings].empty? } ? 1 : 0
    end

    def sync_all(root)
      FileUtils.mkdir_p(root)
      status = sync_repositories(remote: method(:remote_repositories), local: -> { local_repositories(root) },
        key: method(:repository_key), get_name: method(:repository_name),
        clone: ->(repository) { clone_repository(repository, root) }, reserved: method(:reserved_repository?))
      [status, apply_meta_link_changes(meta_link_changes(root), dry_run: false)].max
    end

    # Delete removes every local repository; prune removes those that no longer exist remotely.
    def delete_repositories(command, dry_run:, root:, required_root:)
      destructive_workflow(command, dry_run: dry_run, root: root, required_root: required_root,
        local: -> { local_repositories(root) }, remote: ->(refresh) { remote_repositories(command == 'prune' && !refresh) },
        prunable: ->(remote) { prunable_repositories(remote, root) }, key: method(:repository_key),
        get_name: method(:repository_name), empty_message: empty_message(root),
        remove: ->(repositories) { remove_repositories_and_meta_links(repositories) })
    end

    # Removing a meta repository leaves its owner's links dangling, so they go with it.
    def remove_repositories_and_meta_links(repositories)
      status = remove_repositories(repositories)
      owners = repositories.select { |repository| repository[:name] == META_REPOSITORY && !Shared.path_exists?(repository[:path]) }
                           .map { |repository| { name: repository[:owner], path: File.dirname(repository[:path]) } }
      [status, apply_meta_link_changes(owners.flat_map { |owner| owner_meta_link_changes(owner) }, dry_run: false)].max
    end

    def empty_message(root)
      "No local Git repositories found under #{root}/<owner>/<repository>."
    end

    def owner_folders(root)
      begin
        names = Dir.children(root)
      rescue Errno::ENOENT
        return []
      end
      # GitHub owner names cannot start with a dot, so hidden directories are never owner folders.
      names.select { |name| !name.start_with?('.') && File.lstat(File.join(root, name)).directory? }.sort
           .map { |name| { name: name, path: File.join(root, name) } }
    end

    def local_repositories(root)
      owner_folders(root).flat_map do |owner|
        child_repositories(owner[:path]).reject { |repository| reserved_repository?(repository) }.map do |repository|
          repository.merge(owner: owner[:name], name_with_owner: "#{owner[:name]}/#{repository[:name]}")
        end
      end.sort_by { |repository| repository_key(repository) }
    end

    def prunable_repositories(remote, root)
      names = remote.map { |repository| repository_key(repository) }.to_set
      local_repositories(root).reject { |repository| blacklisted?(repository) || names.include?(repository_key(repository)) }
    end

    def list_local(root)
      local_repositories(root).each { |repository| puts repository[:path] }
      0
    end

    def list_remote
      repositories = remote_repositories
      if repositories.empty?
        puts 'No remote repositories found after applying the blacklists.'
        return 0
      end
      width = repositories.map { |repository| repository_name(repository).length }.max
      repositories.each do |repository|
        labels = []
        labels << repository[:visibility] unless repository[:visibility] == 'public'
        labels << 'archived' if repository[:archived]
        labels << 'reserved name, not synced' if reserved_repository?(repository)
        name = repository_name(repository)
        puts(labels.empty? ? name : "#{name.ljust(width)} (#{labels.join(', ')})")
      end
      0
    rescue StandardError => error
      warn error.message
      1
    end

    def clone_repository(repository, root)
      owner_path = File.join(root, repository[:owner])
      destination = File.join(owner_path, repository[:name])
      if Shared.path_exists?(destination)
        return sync_failure(repository, "destination already exists and is not a repository: #{destination}", method(:repository_name))
      end
      begin
        FileUtils.mkdir_p(owner_path)
      rescue StandardError => error
        return sync_failure(repository, "could not create owner directory: #{error.message}", method(:repository_name))
      end
      result = Shared.run_process('git', ['clone', repository[:ssh_url], destination])
      clone_result(repository, result, method(:repository_name), program: 'Git', fallback: 'git clone failed')
    end
  end
end
