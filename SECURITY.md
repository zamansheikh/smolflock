# Security

## Report a problem

Please do not open a public issue. Use **Report a vulnerability** under the
Security tab of the GitHub repository.

## What SmolFlock protects against

- Someone on your network reading, changing or replaying your jobs.
- A device without your join code using your devices.

- **A false update.** The app only installs a version that is signed with a key which is
  on no server, and Android also checks its own signature. Someone who takes over our
  GitHub account could hide a new version from you, but not send you a program of theirs.
  This starts with the second version you install: compare the checksum of the first one.

## What it does not protect against

- **A device in your flock.** It can read the jobs it works on, and it can return
  wrong answers that pass the checks.
- **Someone who has the join code.** To shut them out, run
  `smolflock init --replace` and join your own devices again.
- **Instructions hidden in a text.** Your documents or a web page can trick a model
  into a wrong answer. It cannot do much more than that: a model in SmolFlock has no
  access to files or programs, and the only thing it can reach is a search in
  Wikipedia, if you allow it.
- **What you search for.** Nothing is looked up until you allow it. After that, the
  model writes a few search words when a question needs them, and your device sends them
  to Wikipedia. The words can tell what you are asking about, and Wikipedia sees your
  internet address. The words are shown above each answer. The chat itself is not sent.
- **Asking for updates.** Once a day the app reads a file from GitHub, which sees your
  internet address but nothing about you or your chats. Turn it off under **Devices**.
- **Being noticed.** Others on the network can see that a flock exists and how
  much data it sends. If you connect over the internet, the relay sees this too, and
  the internet addresses of your devices.
- **Someone who uses your unlocked device.** Chats are stored as plain files that only
  the app can read.

The relay we run, `smolflock.zamansheikh.com`, is the one in this repository. It writes
down no addresses and no content. It sits behind Cloudflare, which can see the same as
a relay: who connects, when, and how much.

The join code is stored as plain text in `~/.smolflock/flock.key`, readable only
by your user.

The encryption uses standard parts in a design of our own, described in
[docs/protocol.md](docs/protocol.md). It has not been audited.
