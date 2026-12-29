module Archon
  module Shared
    extend self

    # The Archon checkout that setup and migrations run from, relative to the home directory.
    CHECKOUT = 'projects/personal/mrzli/archon'

    # Where Archon keeps state on this machine; state_home is XDG_STATE_HOME, which may be unset.
    def state_directory(home:, state_home:)
      File.join(state_home.to_s.empty? ? File.join(home, '.local/state') : state_home, 'archon')
    end
  end
end
