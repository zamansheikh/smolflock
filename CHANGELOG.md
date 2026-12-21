# Changelog

## 0.4.2 (not released yet)

- **Simplify** skill: rewrite a hard text in simple words. Please check dates and
  amounts against the original text.
- **Proofread** skill: correct spelling and grammar paragraph by paragraph, in the app and
  on the command line.
- **Search in your chats**, by title or by any message.
- **Save a chat to a file** on a computer, with the sources of each answer.
- Skills can limit how long an answer is compared with its text: `max_ratio`, `min_ratio`.
- **Quiz** skill: questions to practise with, and their answers, from a text.
- **Tone** skill: make a text more formal or more friendly.
- On a computer, **drag files into Work** instead of choosing them.
- **PDF files in Work**: their text is read on the device. A scanned PDF gets a clear message.
- **A calculator in the chat**: sums are worked out exactly, and the answer shows how.
- The app can be translated. The first screen and the main menus speak Bengali when the
  device does.
- **An iPhone app**, for now only for people who build it themselves. It lends the phone
  while the app is open.

## 0.4.1 (not released yet)

- **Report a harmful answer** with the flag below it. Only that answer is sent, and your
  question if you want.
- The AI refuses hateful, sexual and violent texts more reliably.
- **[Privacy policy](https://smolflock.zamansheikh.com/privacy/)**, also on the About page.
- Over the internet, a device that lost its connection no longer stays in the list.
- Ready for Google Play.

## 0.4.0 (2026-12-14)

- **Your devices answer as a team.** One phone does the math, another one translates. If a
  question in the chat needs it, they work on it together, and you see who does what.
- **Experts to choose from**, for math, code and translation, in the list of models. Lend
  one on a second device. The app shows who is the best at what, and what is missing.
- **About page** with the version, the licenses and a button that looks for updates.
- **Chats in a drawer** on the left, on phones.
- **On Android, this is a new app**, because it got its final name for app stores. It is
  installed next to the old one, with your flock to join again and your model to download
  again. When you no longer need your old chats, remove the old app.
- For the command line: `smolflock team`, `smolflock experts` and `smolflock serve --expert`.
  Anyone can [add an expert](docs/experts.md) with one small text file.

## 0.3.0 (2026-12-13)

- **Updates itself.** The app tells you when there is a new version, and one tap installs
  it, on every system. You need to install this version by hand one last time.
- **Linux app**, as an AppImage for Intel, AMD and ARM.
- **Knows the date and time.**
- **Looks things up in Wikipedia** when a question needs fresh facts, if you allow it. The
  model decides when, and the app shows what it searched for and its sources. Works in the
  app and with `smolflock chat --web`, and needs a model of about 1 GB or more.

## 0.2.0 (2026-12-13)

- **Chat**, in the app and with `smolflock chat`. The strongest device answers, and
  another one takes over if it leaves.
- **Connect over the internet** through a relay that cannot read anything. Run your own
  with `smolflock relay`.
- The app has chat, work and devices, and starts without any other device.
- Recommends a model for your device.
- Tells you when a device nearby is in another flock.

## 0.1.0 (2026-12-12)

First version.

- Join devices with a code and find them on the local network.
- Encrypted connections.
- Share jobs between devices, with leases, checks, retries and backups.
- Skills: summarize, translate, classify, extract.
- App for Mac and Windows to give your flock work and lend the computer.
- Android app that lends a phone, with protection for battery and heat.
- Join by QR code: `smolflock code --qr`.
- Models: any OpenAI-compatible server, or any program.
