require 'fileutils'
require 'open3'
require 'tmpdir'

# Runs the default apps migration against temporary HOME and XDG directories,
# never the real home or the system's applications, and checks the files it
# leaves behind and the package database changes it asks for.

MIGRATION = File.expand_path('../migrations/migrate-default-apps-to-omarchy-4-6.sh', __dir__)

def assert(condition, message = 'assertion failed')
  raise message unless condition
end

def assert_equal(expected, actual)
  assert expected == actual, "expected #{expected.inspect}, got #{actual.inspect}"
end

# A fake pacman and sudo come first on PATH, so the migration never reaches the
# real package manager. The state file holds two lines: mpv's install reason,
# "explicit" (installed by the user), "dependency", or "absent", and its
# "Required By" value. The fake pacman answers -Qe and -Qi from them, and logs
# each change to the database.
FAKE_PACMAN = <<~'BASH'.freeze
  #!/bin/bash
  dir=$(dirname -- "$0")
  install=$(sed -n 1p -- "$dir/state")
  required=$(sed -n 2p -- "$dir/state")
  case "$*" in
    '-Qe mpv') [[ $install == explicit ]] ;;
    '-Qi mpv')
      [[ $install == absent ]] && exit 1
      printf 'Name            : mpv\nRequired By     : %s\n' "$required"
      ;;
    '-D --asdeps mpv')
      printf 'asdeps\n' >> "$dir/calls"
      printf 'dependency\n%s\n' "$required" > "$dir/state"
      ;;
    *) printf 'unexpected pacman arguments: %s\n' "$*" >&2; exit 99 ;;
  esac
BASH

FAKE_SUDO = "#!/bin/bash\nexec \"$@\"\n".freeze

# Creates a home directory and a bin directory holding the fake commands, with
# mpv's install reason and Required By value as given.
def scenario(root, name, install, required = 'None')
  base = File.join(root, name)
  bin = File.join(base, 'bin')
  FileUtils.mkdir_p(bin)
  File.write(File.join(bin, 'state'), "#{install}\n#{required}\n")
  File.write(File.join(bin, 'pacman'), FAKE_PACMAN)
  File.write(File.join(bin, 'sudo'), FAKE_SUDO)
  File.chmod(0o755, File.join(bin, 'pacman'), File.join(bin, 'sudo'))
  [File.join(base, 'home'), bin]
end

# The XDG directories live under the temporary home: XDG_DATA_HOME is
# home/.local/share, and XDG_DATA_DIRS lists home/usr-share and a directory that
# does not exist. extra_env overrides them, and a nil value unsets a variable.
def run_migration(home, bin, extra_env = {})
  env = {
    'HOME' => home,
    'PATH' => "#{bin}:/usr/bin:/bin",
    'XDG_DATA_HOME' => File.join(home, '.local/share'),
    'XDG_DATA_DIRS' => "#{File.join(home, 'usr-share')}:#{File.join(home, 'missing-share')}"
  }.merge(extra_env)
  output, status = Open3.capture2e(env, '/bin/bash', MIGRATION)
  assert status.success?, "migration failed: #{output}"
end

# The package database changes the fake pacman recorded, one per line.
def pacman_changes(bin)
  path = File.join(bin, 'calls')
  File.exist?(path) ? File.read(path) : ''
end

def write_file(path, content)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, content)
end

# Installs a desktop file, given its path under the applications directory of
# a data directory under home, such as '.local/share' and 'kde/kate.desktop'.
def desktop_file(home, data_dir, relative)
  write_file(File.join(home, data_dir, 'applications', relative), "[Desktop Entry]\nName=Test\n")
end

MIMEAPPS_BEFORE = <<~INI.freeze
  # Set by hand
  # old=Gone.desktop
  [Default Applications]
  image/png=mpv.desktop;imv.desktop;
  image/jpeg=omaview.desktop;
  image/webp=xmpv.desktop;
  video/mp4=mpv.desktop;vlc.desktop;
  audio/mpeg=vlc.desktop;mpv.desktop;
  audio/flac=vlc.desktop;
  image/bmp = mpv.desktop;
  video/ogg = vlc.desktop ; mpv.desktop ;
  application/ogg=mpv.desktop;
  application/pdf=mpv.desktop;
  text/plain=mpv.desktop;
  x-scheme-handler/http=firefox.desktop;
  x-scheme-handler/postman=Postman.desktop;
  x-scheme-handler/mailto=HEY.desktop;firefox.desktop;
  text/markdown=kde-kate.desktop;
  text/csv=kde-gone.desktop;

  [Added Associations]
  image/gif=imv.desktop;
  video/webm=omaview.desktop;firefox.desktop;
INI

MIMEAPPS_AFTER = <<~INI.freeze
  # Set by hand
  # old=Gone.desktop
  [Default Applications]
  image/webp=xmpv.desktop;
  video/mp4=vlc.desktop;
  audio/mpeg=vlc.desktop;
  audio/flac=vlc.desktop;
  video/ogg=vlc.desktop;
  application/pdf=mpv.desktop;
  text/plain=mpv.desktop;
  x-scheme-handler/http=firefox.desktop;
  x-scheme-handler/mailto=firefox.desktop;
  text/markdown=kde-kate.desktop;

  [Added Associations]
  video/webm=firefox.desktop;
INI

Dir.mktmpdir('archon-default-apps-migration-') do |root|
  # A missing mimeapps.list and missing mpv directories succeed, and mpv is
  # absent, so the package database is left alone.
  home, bin = scenario(root, 'empty', 'absent')
  run_migration(home, bin)
  assert(!File.exist?(File.join(home, '.config/mimeapps.list')), 'a missing file must stay missing')
  assert_equal('', pacman_changes(bin))

  # Media handlers go, and so do handlers with no desktop file, in every section,
  # including the one whose ID sits in a subdirectory. Installed handlers stay,
  # including mpv outside the media lines. Other handlers on mixed lines stay,
  # and comments, other lines, and sections stay in order. mpv is explicit and
  # required by owe, so it becomes a dependency.
  home, bin = scenario(root, 'home', 'explicit', 'owe')
  mimeapps = File.join(home, '.config/mimeapps.list')
  write_file(mimeapps, MIMEAPPS_BEFORE)
  desktop_file(home, '.local/share', 'firefox.desktop')
  desktop_file(home, '.local/share', 'vlc.desktop')
  desktop_file(home, '.local/share', 'xmpv.desktop')
  desktop_file(home, 'usr-share', 'mpv.desktop')
  desktop_file(home, 'usr-share', 'kde/kate.desktop')
  write_file(File.join(home, '.config/mpv/mpv.conf'), "profile=gpu-hq\n")
  write_file(File.join(home, '.cache/mpv/shaders/cache.bin'), 'cache')
  write_file(File.join(home, '.config/other/keep.conf'), 'keep')

  run_migration(home, bin)
  assert_equal(MIMEAPPS_AFTER, File.read(mimeapps))
  assert(!File.exist?(File.join(home, '.config/mpv')), '~/.config/mpv must be removed')
  assert(!File.exist?(File.join(home, '.cache/mpv')), '~/.cache/mpv must be removed')
  assert_equal('keep', File.read(File.join(home, '.config/other/keep.conf')))
  assert_equal("asdeps\n", pacman_changes(bin))

  # A second run changes neither the file nor the package database.
  run_migration(home, bin)
  assert_equal(MIMEAPPS_AFTER, File.read(mimeapps))
  assert_equal("asdeps\n", pacman_changes(bin))

  # mpv that nothing requires stays explicit, so it never becomes an orphan.
  home, bin = scenario(root, 'unrequired', 'explicit', 'None')
  run_migration(home, bin)
  assert_equal('', pacman_changes(bin))

  # Without XDG_DATA_HOME, the desktop files are looked up in ~/.local/share.
  home, bin = scenario(root, 'default-data-home', 'absent')
  default_home = File.join(home, '.config/mimeapps.list')
  write_file(default_home, "[Default Applications]\nx-scheme-handler/http=firefox.desktop;Postman.desktop\n")
  desktop_file(home, '.local/share', 'firefox.desktop')
  run_migration(home, bin, 'XDG_DATA_HOME' => nil)
  assert_equal("[Default Applications]\nx-scheme-handler/http=firefox.desktop;\n", File.read(default_home))

  # A file that holds only media lines is removed, as on a new install.
  home, bin = scenario(root, 'only-media', 'absent')
  FileUtils.mkdir_p(File.join(home, '.local/share/applications'))
  only_media = File.join(home, '.config/mimeapps.list')
  write_file(only_media, "image/png=mpv.desktop;\nvideo/mp4=imv.desktop;\n")
  run_migration(home, bin)
  assert(!File.exist?(only_media), 'a file left with no lines must be removed')

  # A file that keeps only section headers stays, because its sections are kept.
  home, bin = scenario(root, 'headers', 'absent')
  FileUtils.mkdir_p(File.join(home, '.local/share/applications'))
  headers = File.join(home, '.config/mimeapps.list')
  write_file(headers, "[Default Applications]\nimage/png=mpv.desktop;\n")
  run_migration(home, bin)
  assert_equal("[Default Applications]\n", File.read(headers))

  # A file with no stale handlers is not rewritten: its bytes and modification
  # time stay the same, even without a final newline.
  home, bin = scenario(root, 'unchanged', 'dependency', 'owe')
  unchanged = File.join(home, '.config/mimeapps.list')
  write_file(unchanged, "[Default Applications]\ntext/plain=firefox.desktop")
  desktop_file(home, '.local/share', 'firefox.desktop')
  old_time = Time.at(1_000_000_000)
  File.utime(old_time, old_time, unchanged)
  run_migration(home, bin)
  assert_equal("[Default Applications]\ntext/plain=firefox.desktop", File.read(unchanged))
  assert_equal(old_time.to_i, File.mtime(unchanged).to_i)
  assert_equal('', pacman_changes(bin))

  # With no applications directory in any searched location, every handler would
  # look missing, so the migration stops before it changes anything, mpv included.
  home, bin = scenario(root, 'no-apps-dirs', 'explicit', 'owe')
  no_apps = File.join(home, '.config/mimeapps.list')
  write_file(no_apps, "[Default Applications]\ntext/plain=firefox.desktop\n")
  output, status = Open3.capture2e({ 'HOME' => home, 'PATH' => "#{bin}:/usr/bin:/bin",
                                     'XDG_DATA_HOME' => File.join(home, '.local/share'),
                                     'XDG_DATA_DIRS' => File.join(home, 'missing-share') },
                                   '/bin/bash', MIGRATION)
  assert !status.success?, "no applications directory must fail: #{output}"
  assert_equal("[Default Applications]\ntext/plain=firefox.desktop\n", File.read(no_apps))
  assert_equal('', pacman_changes(bin))

  # When an applications directory cannot be read, the migration stops before it
  # changes mimeapps.list, so no handler is removed on a guess. Root reads any
  # directory, so the check is skipped there.
  if Process.uid == 0
    puts 'Skipped the unreadable directory check: it needs a user other than root.'
  else
    home, bin = scenario(root, 'unreadable', 'absent')
    unreadable = File.join(home, '.config/mimeapps.list')
    write_file(unreadable, "[Default Applications]\ntext/plain=firefox.desktop\n")
    desktop_file(home, '.local/share', 'firefox.desktop')
    locked = File.join(home, '.local/share/applications/locked')
    desktop_file(home, '.local/share', 'locked/app.desktop')
    File.chmod(0o000, locked)
    begin
      output, status = Open3.capture2e({ 'HOME' => home, 'PATH' => "#{bin}:/usr/bin:/bin",
                                         'XDG_DATA_HOME' => File.join(home, '.local/share'),
                                         'XDG_DATA_DIRS' => File.join(home, 'missing-share') },
                                       '/bin/bash', MIGRATION)
      assert !status.success?, "an unreadable applications directory must fail: #{output}"
      assert_equal("[Default Applications]\ntext/plain=firefox.desktop\n", File.read(unreadable))
    ensure
      File.chmod(0o755, locked)
    end
  end
end

puts 'Default apps migration tests passed.'
