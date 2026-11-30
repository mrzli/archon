require_relative 'test_helpers'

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
  %w[.workspace github .github-old].each { |name| assert !Projects.reserved_repository?({ name: name }) }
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
    %w[Beta/repository alpha/second alpha/first alpha/not-a-repository/nested direct/.git/repository alpha/.workspace
       alpha/.github alpha/.CLAUDE .claude/worktrees].each do |name|
      FileUtils.mkdir_p(File.join(root, name, '.git'))
    end
    File.symlink(File.join(root, 'alpha'), File.join(root, 'symlink-owner'))
    File.symlink(File.join(root, 'alpha/first'), File.join(root, 'alpha/symlink-repo'))
    result = run_archon(%w[projects delete --dry-run])
    equal 0, result[:status]
    equal %w[alpha/.workspace alpha/first alpha/second Beta/repository].map { |name| File.join(root, name) }, result[:stdout].lines.drop(1).map(&:strip)
    assert File.directory?(File.join(root, 'alpha/first/.git'))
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
