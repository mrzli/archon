require_relative 'test_helpers'
require_relative 'workspace_helpers'

Projects = Archon::Projects

test('project inventory parses rows and rejects incomplete data') do
  repository = Projects.parse_repository("1\tOwner/Repo\tssh-url\ttrue\tprivate")
  equal({ id: '1', owner: 'Owner', name: 'Repo', name_with_owner: 'Owner/Repo', ssh_url: 'ssh-url', archived: true, visibility: 'private' }, repository)
  ['', "1\tOwner/Repo", "\tOwner/Repo\tssh\tfalse\tpublic", "1\tOwner/\tssh\tfalse\tpublic",
   "1\t/Repo\tssh\tfalse\tpublic", "1\tOwner/Repo\t\tfalse\tpublic", "1\tOwner/Repo\tssh\tyes\tpublic",
   "1\tOwner/Repo\tssh\tfalse\t"].each do |row|
    raises(/GitHub returned incomplete repository data:/) { Projects.parse_repository(row) }
  end
end

test('project inventory keys and exclusions are case insensitive') do
  repository = { owner: 'Owner', name_with_owner: 'Owner/Repo' }
  equal 'owner/repo', Projects.repository_key(repository)
  assert Projects.blacklisted?(repository, ['OWNER'], [])
  assert Projects.blacklisted?(repository, [], ['OWNER/REPO'])
  assert !Projects.blacklisted?(repository, [], [])
  %w[.agents .claude .codex .git .GitHub .vscode].each { |name| assert Projects.reserved_repository?({ name: name }) }
  %w[.meta github .github-old].each { |name| assert !Projects.reserved_repository?({ name: name }) }
  equal ['Owner/Repo'], Projects.blacklist_lookup_names(['Owner/Repo', 'OWNER/REPO', 'invalid'])
end

test('blacklist validation accepts canonical owned repositories and aggregates policy errors') do
  owners, repositories = Projects.validate_blacklists('user', ['Org'], { 'user/repo' => 'User/Repo', 'org/repo' => 'Org/Repo' },
    organization_blacklist: ['ORG'], repository_blacklist: %w[user/repo org/repo])
  equal Set['org'], owners
  equal Set['user/repo', 'org/repo'], repositories
  begin
    Projects.validate_blacklists('user', ['Org'], { 'user/old' => 'user/new', 'outsider/repo' => 'outsider/repo' },
      organization_blacklist: ['invalid/name', 'Org', 'ORG', 'Missing'],
      repository_blacklist: ['invalid', 'user/absent', 'USER/ABSENT', 'user/old', 'outsider/repo'])
    raise 'validation accepted an invalid policy'
  rescue StandardError => error
    ['Invalid organization', 'Duplicate organization', 'not an active organization', 'Invalid repository',
     'does not exist or is not accessible', 'Duplicate repository', 'is now "user/new"', 'is not owned by'].each do |message|
      assert error.message.include?(message), error.message
    end
  end
end

test('projects list paginated filtered and deduplicated remotes') do
  fixture do |fixture|
    fake_github(fixture)
    ENV['TEST_USER_REPOS'] = "1\ttest-user/Zeta\tssh-zeta\tfalse\tpublic\n2\tAlphaOrg/Shared\tssh-shared\tfalse\tpublic"
    ENV['TEST_ORG_REPOS'] = "2\talphaorg/shared\tssh-shared\ttrue\tprivate\n3\tAlphaOrg/Alpha\tssh-alpha\tfalse\tpublic\n" \
                            "4\tAlphaOrg/.github\tssh-github\tfalse\tpublic"
    result = run_archon(%w[projects remote])
    equal 0, result[:status]
    equal "AlphaOrg/.github (reserved name, not synced)\nAlphaOrg/Alpha\nalphaorg/shared  (private, archived)\ntest-user/Zeta\n",
          result[:stdout]
    calls = File.read(File.join(fixture[:home], 'gh-calls'))
    ['user/memberships/orgs?', 'user/repos?', 'orgs/AlphaOrg/repos?'].each do |endpoint|
      assert calls.include?("--paginate #{endpoint}")
    end
    Projects::ORGANIZATION_BLACKLIST.each { |owner| assert !calls.include?("orgs/#{owner}/repos") }
    ENV['TEST_ORGS'] = ''
    equal 1, run_archon(%w[projects remote])[:status]
    ENV['TEST_USER'] = ''
    assert run_archon(%w[projects remote])[:stderr].include?('empty username')
  end
end

test('project discovery preserves depth, sorting, symlink exclusion, and dry run safety') do
  fixture do |fixture|
    root = File.join(fixture[:home], 'projects/personal')
    %w[Beta/repository alpha/second alpha/first alpha/not-a-repository/nested direct/.git/repository alpha/.meta
       alpha/.github alpha/.CLAUDE .claude/worktrees].each do |name|
      FileUtils.mkdir_p(File.join(root, name, '.git'))
    end
    File.symlink(File.join(root, 'alpha'), File.join(root, 'symlink-owner'))
    File.symlink(File.join(root, 'alpha/first'), File.join(root, 'alpha/symlink-repo'))
    result = run_archon(%w[projects delete --dry-run])
    equal 0, result[:status]
    equal %w[alpha/.meta alpha/first alpha/second Beta/repository].map { |name| File.join(root, name) }, result[:stdout].lines.drop(1).map(&:strip)
    assert File.directory?(File.join(root, 'alpha/first/.git'))
  end
end

test('projects local prints sorted repository paths only and nothing without repositories') do
  fixture do |fixture|
    root = File.join(fixture[:home], 'projects/personal')
    result = run_archon(%w[projects local])
    equal [0, ''], [result[:status], result[:stdout]]
    %w[Beta/repository alpha/second alpha/first alpha/.meta alpha/.github alpha/.CLAUDE].each do |name|
      FileUtils.mkdir_p(File.join(root, name, '.git'))
    end
    FileUtils.mkdir_p(File.join(root, 'alpha/not-a-repository'))
    File.write(File.join(root, 'alpha/not-a-repository/file'), 'content')
    expected = %w[alpha/.meta alpha/first alpha/second Beta/repository].map { |name| File.join(root, name) }
    result = run_archon(%w[projects local])
    equal [0, "#{expected.join("\n")}\n", ''], [result[:status], result[:stdout], result[:stderr]]
    equal expected.join("\n") + "\n", run_archon(%w[p local])[:stdout]
    FileUtils.rm_r(root)
    result = run_archon(%w[projects local])
    equal [0, '', ''], [result[:status], result[:stdout], result[:stderr]]
    FileUtils.mkdir_p(root)
    result = run_archon(%w[projects local])
    equal [0, '', ''], [result[:status], result[:stdout], result[:stderr]]
  end
end

test('projects sync skips reserved repository names and leaves local reserved folders alone') do
  fixture do |fixture|
    fake_github(fixture)
    ENV['TEST_ORG_REPOS'] = "1\tAlphaOrg/.github\tunused\tfalse\tpublic\n2\tAlphaOrg/.claude\tunused\tfalse\tpublic"
    local = File.join(fixture[:home], 'projects/personal/AlphaOrg/.claude')
    FileUtils.mkdir_p(File.join(local, '.git'))
    result = run_archon(%w[projects sync])
    equal 0, result[:status]
    equal "Synchronizing 2 repositories...\n[1/2] AlphaOrg/.claude  skipped: reserved repository name\n" \
          "[2/2] AlphaOrg/.github  skipped: reserved repository name\n", result[:stdout]
    assert !File.exist?(File.join(fixture[:home], 'projects/personal/AlphaOrg/.github'))
    equal ['.git'], Dir.children(local)
  end
end

test('projects sync refuses an occupied clone destination and preserves its files') do
  fixture do |fixture|
    fake_github(fixture)
    ENV['TEST_ORG_REPOS'] = "1\tAlphaOrg/alpha\tunused\tfalse\tpublic"
    destination = File.join(fixture[:home], 'projects/personal/AlphaOrg/alpha')
    FileUtils.mkdir_p(destination)
    File.write(File.join(destination, 'keep'), 'safe')
    result = run_archon(%w[projects sync])
    equal 1, result[:status]
    assert result[:stdout].include?('ERROR: destination already exists and is not a repository:')
    equal 'safe', File.read(File.join(destination, 'keep'))
  end
end

[[nil, 0, nil], ['7', 1, 'npm exited with status 7']].each do |failure, status, message|
  test("projects refresh-list runs the list repository's refresh script#{failure ? ' and reports its failure' : ''}") do
    fixture do |fixture|
      repository = File.join(fixture[:home], 'projects/personal/mrzli/repos')
      FileUtils.mkdir_p(File.join(repository, '.git'))
      write_executable(File.join(fixture[:bin], 'npm'), <<~'SH')
        #!/bin/sh
        printf '%s\t%s\n' "$PWD" "$*" >> "$HOME/npm-calls"
        echo 'refresh output'
        exit "${TEST_NPM_STATUS:-0}"
      SH
      result = run_archon(%w[projects refresh-list], 'TEST_NPM_STATUS' => failure)
      equal status, result[:status]
      equal "refresh output\n", result[:stdout]
      equal ["#{repository}\trun refresh"], File.readlines(File.join(fixture[:home], 'npm-calls'), chomp: true)
      equal(message ? "Could not refresh mrzli/repos: #{message}\n" : '', result[:stderr])
    end
  end
end

test('projects refresh-list requires a local list repository and runs nothing without it') do
  fixture do |fixture|
    write_executable(File.join(fixture[:bin], 'npm'), "#!/bin/sh\ntouch \"$HOME/npm-called\"\n")
    FileUtils.mkdir_p(File.join(fixture[:home], 'projects/personal/mrzli/repos'))
    result = run_archon(%w[projects refresh-list])
    equal 1, result[:status]
    assert result[:stderr].include?('mrzli/repos was not found'), result[:stderr]
    assert result[:stderr].include?('archon projects sync'), result[:stderr]
    assert !File.exist?(File.join(fixture[:home], 'npm-called'))
  end
end

test('projects refresh-list reports a missing npm') do
  fixture do |fixture|
    FileUtils.mkdir_p(File.join(fixture[:home], 'projects/personal/mrzli/repos/.git'))
    result = run_archon(%w[projects refresh-list], 'PATH' => fixture[:bin])
    equal 1, result[:status]
    equal "Could not refresh mrzli/repos: npm was not found\n", result[:stderr]
  end
end

def meta_root_entries(owner_path, *names)
  names.each do |name|
    path = File.join(owner_path, '.meta/root', name)
    FileUtils.mkdir_p(File.dirname(path))
    name.start_with?('.') ? FileUtils.mkdir_p(path) : File.write(path, name)
  end
end

def owner_links(owner_path)
  Dir.children(owner_path).select { |name| File.symlink?(File.join(owner_path, name)) }.sort
     .to_h { |name| [name, File.readlink(File.join(owner_path, name))] }
end

test('projects meta links new entries, repairs and removes its own links, and leaves others alone') do
  fixture do |fixture|
    owner = File.join(fixture[:home], 'projects/personal/owner')
    meta_root_entries(owner, 'AGENTS.md', '.claude', 'nested/deep.md', 'renamed.md')
    File.symlink(File.join(owner, '.meta/root/AGENTS.md'), File.join(owner, 'renamed.md'))
    File.symlink('.meta/root/removed.md', File.join(owner, 'removed.md'))
    File.symlink('.meta/root/../root/AGENTS.md', File.join(owner, 'also-owned'))
    File.symlink('elsewhere', File.join(owner, 'unrelated'))
    File.symlink('.meta/rootless/x', File.join(owner, 'lookalike'))
    result = run_archon(%w[projects meta])
    equal 0, result[:status]
    equal "Linked owner/.claude -> .meta/root/.claude\nLinked owner/AGENTS.md -> .meta/root/AGENTS.md\n" \
          "Linked owner/nested -> .meta/root/nested\nRepaired owner/renamed.md -> .meta/root/renamed.md\n" \
          "Removed link owner/also-owned\nRemoved link owner/removed.md\n", result[:stdout]
    equal '', result[:stderr]
    equal({ '.claude' => '.meta/root/.claude', 'AGENTS.md' => '.meta/root/AGENTS.md', 'lookalike' => '.meta/rootless/x',
            'nested' => '.meta/root/nested', 'renamed.md' => '.meta/root/renamed.md', 'unrelated' => 'elsewhere' },
          owner_links(owner))
    equal 'AGENTS.md', File.read(File.join(owner, 'AGENTS.md'))
    assert File.directory?(File.join(owner, '.claude'))
    result = run_archon(%w[projects meta])
    equal 0, result[:status]
    equal "Owner folder links are up to date.\n", result[:stdout]
  end
end

test('projects meta reports files and foreign links in the way without replacing them') do
  fixture do |fixture|
    owner = File.join(fixture[:home], 'projects/personal/owner')
    meta_root_entries(owner, 'AGENTS.md', 'linked.md', 'tools', 'other.md')
    File.write(File.join(owner, 'AGENTS.md'), 'local copy')
    FileUtils.mkdir_p(File.join(owner, 'tools/.git'))
    File.symlink('elsewhere', File.join(owner, 'other.md'))
    result = run_archon(%w[projects meta])
    equal 1, result[:status]
    equal "Linked owner/linked.md -> .meta/root/linked.md\n", result[:stdout]
    %w[AGENTS.md other.md tools].each do |name|
      assert result[:stderr].include?("Not linked owner/#{name}: #{File.join(owner, name)} already exists and is not a link " \
                                      'into .meta/root/. Move it away to link it.'), result[:stderr]
    end
    equal 'local copy', File.read(File.join(owner, 'AGENTS.md'))
    equal 'elsewhere', File.readlink(File.join(owner, 'other.md'))
    assert File.directory?(File.join(owner, 'tools/.git'))
  end
end

test('projects meta gives owners without a meta root nothing and removes their leftover links') do
  fixture do |fixture|
    root = File.join(fixture[:home], 'projects/personal')
    FileUtils.mkdir_p(File.join(root, 'plain/repository/.git'))
    FileUtils.mkdir_p(File.join(root, 'empty-meta/.meta/.git'))
    FileUtils.mkdir_p(File.join(root, 'leftover'))
    File.symlink('.meta/root/AGENTS.md', File.join(root, 'leftover/AGENTS.md'))
    result = run_archon(%w[projects meta])
    equal 0, result[:status]
    equal "Removed link leftover/AGENTS.md\n", result[:stdout]
    equal ['repository'], Dir.children(File.join(root, 'plain'))
    equal ['.meta'], Dir.children(File.join(root, 'empty-meta'))
    equal [], Dir.children(File.join(root, 'leftover'))
  end
end

test('projects meta treats a missing root as up to date and does not create it') do
  fixture do |fixture|
    result = run_archon(%w[projects meta])
    equal 0, result[:status]
    equal "Owner folder links are up to date.\n", result[:stdout]
    assert !File.exist?(File.join(fixture[:home], 'projects'))
  end
end

test('projects meta dry run lists link changes and reports collisions without changing anything') do
  fixture do |fixture|
    owner = File.join(fixture[:home], 'projects/personal/owner')
    meta_root_entries(owner, 'AGENTS.md', 'new.md', 'taken.md')
    File.symlink('.meta/root/../root/AGENTS.md', File.join(owner, 'AGENTS.md'))
    File.symlink('.meta/root/gone.md', File.join(owner, 'gone.md'))
    File.write(File.join(owner, 'taken.md'), 'keep')
    before = owner_links(owner)
    result = run_archon(%w[projects meta --dry-run])
    equal 1, result[:status]
    equal "Dry run; the following links would change:\n  repair owner/AGENTS.md -> .meta/root/AGENTS.md\n" \
          "  link owner/new.md -> .meta/root/new.md\n  remove owner/gone.md\n", result[:stdout]
    assert result[:stderr].include?('Not linked owner/taken.md:'), result[:stderr]
    equal before, owner_links(owner)
    equal 'keep', File.read(File.join(owner, 'taken.md'))
  end
end

test('projects sync links meta root entries after cloning') do
  fixture do |fixture|
    fake_github(fixture)
    ENV['TEST_USER_REPOS'] = "1\ttest-user/.meta\tunused\tfalse\tpublic"
    write_executable(File.join(fixture[:bin], 'git'), <<~'SH')
      #!/bin/sh
      [ "$1" = clone ] || exit 99
      mkdir -p "$3/.git" "$3/root" && printf 'shared' > "$3/root/AGENTS.md"
    SH
    result = run_archon(%w[projects sync])
    equal 0, result[:status]
    assert result[:stdout].end_with?("test-user/.meta  cloned\nLinked test-user/AGENTS.md -> .meta/root/AGENTS.md\n"), result[:stdout]
    equal 'shared', File.read(File.join(fixture[:home], 'projects/personal/test-user/AGENTS.md'))
  end
end

test('removing a meta repository removes its owner links and keeps other owners links') do
  fixture do |fixture|
    root = File.join(fixture[:home], 'projects/personal')
    %w[removed kept].each do |name|
      owner = File.join(root, name)
      meta_root_entries(owner, 'AGENTS.md')
      FileUtils.mkdir_p(File.join(owner, '.meta/.git'))
      File.symlink('.meta/root/AGENTS.md', File.join(owner, 'AGENTS.md'))
    end
    File.write(File.join(root, 'removed/notes.md'), 'keep')
    repositories = Projects.local_repositories(root).select { |repository| repository[:owner] == 'removed' }
    result, output, = capture { Projects.remove_repositories_and_meta_links(repositories) }
    equal 0, result
    assert output.include?('Removed link removed/AGENTS.md'), output
    equal ['notes.md'], Dir.children(File.join(root, 'removed'))
    equal({ 'AGENTS.md' => '.meta/root/AGENTS.md' }, owner_links(File.join(root, 'kept')))
  end
end

test('projects delete removes meta links along with the meta repository') do
  fixture do |fixture|
    owner = File.join(fixture[:home], 'projects/personal/owner')
    meta_root_entries(owner, 'AGENTS.md')
    initialize_repository(File.join(owner, '.meta'))
    File.symlink('.meta/root/AGENTS.md', File.join(owner, 'AGENTS.md'))
    status, transcript = workspace_terminal(%w[projects delete]) do |master, wait|
      wait.call('Type "delete"')
      master.write("delete\ndelete\n")
      wait.call('Removed link owner/AGENTS.md')
    end
    equal 0, status
    assert transcript.include?('Deleted 1 repositories.'), transcript
    equal [], Dir.children(owner)
  end
end

test('removing other repositories leaves meta links in place') do
  fixture do |fixture|
    owner = File.join(fixture[:home], 'projects/personal/owner')
    meta_root_entries(owner, 'AGENTS.md')
    FileUtils.mkdir_p(File.join(owner, '.meta/.git'))
    FileUtils.mkdir_p(File.join(owner, 'project/.git'))
    File.symlink('.meta/root/AGENTS.md', File.join(owner, 'AGENTS.md'))
    repositories = Projects.local_repositories(File.dirname(owner)).reject { |repository| repository[:name] == '.meta' }
    result, output, = capture { Projects.remove_repositories_and_meta_links(repositories) }
    equal 0, result
    assert !output.include?('Removed link'), output
    equal({ 'AGENTS.md' => '.meta/root/AGENTS.md' }, owner_links(owner))
  end
end
