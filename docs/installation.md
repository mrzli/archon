# Installing a new machine

This guide turns a new computer into my workstation: install Omarchy, run Archon's setup, and finish a few manual steps. The [Omarchy manual](https://learn.omacom.io/2/the-omarchy-manual/50/getting-started) covers the Omarchy installation in more detail.

## Create a bootable USB drive

On an existing Linux computer, download and run the script that writes the Omarchy ISO to a USB drive. It guides you through each step and erases the drive you choose.

```bash
curl -fsSLO https://raw.githubusercontent.com/mrzli/archon/master/scripts/burn-omarchy-usb.sh
bash burn-omarchy-usb.sh
```

## Install Omarchy

Boot the new computer from the USB drive and follow the installer. It asks for these, in order:

1. Welcome screen: press `ENTER` to start the install. Where the USB drive offers it, `SPACE` starts Omarchy to try it out instead, without installing.
2. Language.
3. Keyboard layout, such as `English (US)`.
4. Timezone, such as `Europe/Berlin`.
5. Username, such as `alex`.
6. Password, entered twice. It is used for the user, root, and disk encryption.
7. Confirmation of these answers.
8. Install disk. The installer skips this question when the computer has only one disk.
9. Installation mode: **Full disk install**, **Free space install (alongside existing data)**, or **Choose a different disk**. The installer skips this question and uses a full disk install when the disk has no partition table or no free space. It offers the free space install only on UEFI computers, and **Choose a different disk** only when the computer has more than one disk. When only one option remains, it skips the question and uses that option.
10. Confirmation of the install. A full disk install overwrites everything on the disk. Every install is encrypted.

The installer does not ask for a hostname. It names the computer after the username and the hardware, such as `alex-dell-xps14`. To change the name later, open the Omarchy menu and choose **Setup > Network > Hostname**.

## Connect to the internet

Skip this if the computer is already online, such as over ethernet. The installer does not set up Wi-Fi. Signing in to GitHub, cloning, and setup all need the internet.

1. Press `SUPER + CTRL + N` to open the Network panel.
2. Press the down arrow to show the selection, select the network with the arrow keys, and press `ENTER`. You can also click the network.
3. If asked, enter the Wi-Fi password and press `ENTER`.
4. Wait for the network to show **Connected**, then press `ESCAPE` to close the panel.

## Run setup

Install the GitHub CLI, which Omarchy 4.6 does not include by default, and sign in to it:

```bash
omarchy pkg add github-cli
gh auth login \
  --hostname github.com \
  --git-protocol ssh \
  --web \
  --skip-ssh-key
# Follow the prompts and sign in through the browser.
```

Clone this repository:

```bash
archon_dir="${XDG_DATA_HOME:-$HOME/.local/share}/archon/repo"
mkdir -p "$(dirname "$archon_dir")"
git \
  -c credential.helper= \
  -c credential.helper='!gh auth git-credential' \
  clone https://github.com/mrzli/archon.git "$archon_dir"
```

Run the setup script:

```bash
"${XDG_DATA_HOME:-$HOME/.local/share}/archon/repo/setup.sh"
```

## Manual steps

### Google Chrome

Sign in to:

- Gmail
- YouTube
- GitHub
- X
- AI assistants, such as Claude, ChatGPT, and Grok

Add these extensions:

- Bitwarden, and sign in to it.
- StayFocusd.
- uBlock Origin Lite.
- Redux DevTools, if needed.

### Applications

Sign in to:

- Claude Code, by running `claude` once.
- Codex, by running `codex` once.
- Any remaining applications, such as Steam or Battle.net.

### GitHub SSH key

Setup installs the Archon CLI, which creates the key. The initial HTTPS clone and setup do not need it.

```bash
archon admin github ssh create
# Copies the public key to the clipboard.
```

Add the key to GitHub:

1. Go to <https://github.com/settings/keys>.
2. Click **New SSH key**.
3. Enter a name, such as `workstation`.
4. Paste the public key from the clipboard.
5. Click **Add SSH key**.

Test the connection:

```bash
archon admin github ssh test
```

## Clone my projects

Clone all my repositories over SSH, including this one at `~/projects/personal/mrzli/archon`:

```bash
arc projects sync
```

From now on, setup runs from that checkout. To apply a change, pull it there and run `arc setup`. Setup no longer uses the first clone in `~/.local/share/archon/repo`.

## Set up secrets

Create the secrets store, which lists every secret name with an empty value:

```bash
arc projects secrets init
```

Open `~/.local/share/archon/secrets/secrets.env` and fill in the values, for example from the password manager.

Generate each project's `.env` file from its template:

```bash
arc projects secrets sync
```

## Connect to another computer

Optional. With SSH, a terminal on one computer can run commands on another one in the same network, such as from the laptop on the desktop. The computer to connect from needs its [SSH key on GitHub](#github-ssh-key) first.

On the computer to reach, turn on the SSH server:

```bash
omarchy setup security sshd --gh-keys mrzli
hostname
```

The first command allows logins with every key that is on the GitHub account at that moment, and turns password logins off. Check <https://github.com/mrzli.keys> before running it, and run it again after adding a key for another computer. It only adds keys. To stop a computer from connecting, also delete its line from `~/.ssh/authorized_keys` on the computer to reach. The second command prints the name that the next step needs.

On the computer to connect from, give the other one a short name in `~/.ssh/config`. Replace `mrzli-arch` with the name that `hostname` printed, and `mrzli` with the username on that computer if it differs:

```bash
cat >> ~/.ssh/config <<'CONFIG'

Host desktop
  HostName mrzli-arch.home
  User mrzli
  IdentityFile ~/.ssh/id_ed25519_github
  IdentitiesOnly yes
CONFIG
```

The ending `.home` comes from the router. If the name is not found, use `.local` instead, or the computer's IP address.

If `~/.ssh/config` already has a `Host desktop` entry, edit it instead of adding another, because SSH uses the first one. If the other computer was replaced or reinstalled under the same name, remove its old key first with `ssh-keygen -R mrzli-arch.home`, using the name from `HostName`.

Connect:

```bash
ssh desktop
```

The first time, SSH shows the fingerprint of the other computer's key and asks whether to continue. Compare it with the one that this command prints on the other computer itself, then enter `yes`:

```bash
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```

`exit` ends the connection. Do not restart a computer over SSH unless someone is next to it, because its encrypted disk needs the password at its own keyboard.
