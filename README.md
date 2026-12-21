<p align="center">
  <img src="docs/assets/banner.svg" alt="SmolFlock: your phones and computers, one AI team." width="100%">
</p>

<p align="center">
  <a href="https://github.com/zamansheikh/smolflock/actions/workflows/ci.yml"><img src="https://github.com/zamansheikh/smolflock/actions/workflows/ci.yml/badge.svg" alt="Tests"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache_2.0-FF6B4A" alt="Apache 2.0 license"></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/Dart-3.8+-7CC6E8" alt="Dart 3.8 or newer"></a>
  <a href="CONTRIBUTING.md"><img src="https://img.shields.io/badge/contributions-welcome-FFB627" alt="Contributions welcome"></a>
</p>

<p align="center">
  <a href="https://play.google.com/store/apps/details?id=com.silifton.smolflock"><img src="https://play.google.com/intl/en_us/badges/static/images/badges/en_badge_web_generic.png" alt="Get it on Google Play" height="64"></a>
</p>

<p align="center">
  <a href="https://smolflock.zamansheikh.com">Website</a> ·
  <a href="#download">Download</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="docs/skills.md">Write a skill</a> ·
  <a href="docs/roadmap.md">Roadmap</a> ·
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

<p align="center">
  <strong>English</strong> · <a href="docs/readme/README.id.md">Bahasa Indonesia</a> · <a href="docs/readme/README.bn.md">বাংলা</a>
</p>

**SmolFlock is AI that belongs to you.** Chat with it, and give it big piles of
work. It runs on your own phones and computers, and they help each other: your phone
can ask the stronger computer at home, and carry on alone when you are offline.

No subscription. No account. No data center. Your words stay on devices you own.

<p align="center">
  <img src="docs/assets/desktop.png" alt="Chatting with SmolFlock on a computer." width="100%">
</p>

## Chat

- **Private.** Your own devices answer your questions. Chats are kept on the device
  where you write them.
- **Offline.** A phone with a model answers without internet.
- **Up to date, if you allow it.** The model decides when a question needs fresh facts,
  looks them up in Wikipedia and shows its sources. It sends a few search words, not
  your chat.
- **Together.** The strongest device answers. If it leaves in the middle of a
  sentence, the next one takes over.
- **As a team.** Give your devices different [experts](docs/experts.md): one for math, one
  for translating, one for code. When a question needs several, they answer it together.

<p align="center">
  <img src="docs/assets/app.png" alt="The SmolFlock app on a phone: a new chat, an answer, and the devices." width="100%">
</p>

Small models are not ChatGPT or Claude. They are good at explaining, writing,
translating and simple code, and they sometimes state wrong facts with confidence.
The bigger the model, the better: we recommend Gemma 4 E2B on a computer.

## Work

Give your flock a big pile of work and it splits it up, shares it out, checks every
answer and recovers when a device disappears.

<p align="center">
  <img src="docs/assets/demo.svg" alt="Replay of a real demo run: 40 jobs on four simulated phones. The fastest phone is unplugged and all 40 jobs still finish." width="100%">
</p>

## Why SmolFlock

**It's yours.** The models run on your hardware and the work travels over your own
network, encrypted.

**It's free.** Open source, open models, and devices that are already paid for.

**It doesn't give up.** Unplug a device in the middle of a job. Another one picks
it up.

**It checks its work.** An answer that breaks the rules is tried again somewhere
else. If it still fails, you are told.

## Download

| | |
|---|---|
| **Mac** | [Disk image](https://github.com/zamansheikh/smolflock/releases/latest) for macOS 14 or newer, Apple and Intel |
| **Windows** | [Installer](https://github.com/zamansheikh/smolflock/releases/latest) for Windows 10 or newer, 64-bit |
| **Android** | [Google Play](https://play.google.com/store/apps/details?id=com.silifton.smolflock) (early access), or the [APK](https://github.com/zamansheikh/smolflock/releases/latest), for Android 7 or newer, 64-bit |
| **Linux** | [AppImage](https://github.com/zamansheikh/smolflock/releases/latest) for Ubuntu 24.04, Debian 13, Fedora 40 or newer, on Intel, AMD and ARM |

Open the app, choose **Start**, pick a model and chat. To connect your other devices,
choose **Add another device** here and **Join my other devices** there.

From 0.3.0 on, the app tells you when there is a new version, and one tap installs it. On
Android, choose Google Play or the APK and stay with it: to change later, you have to remove
the app, and your chats and models go with it.

<details>
<summary>Your computer warns you about the app?</summary>

The files on this page have no paid developer certificate, so your device does not know who
made them. Only continue if you downloaded them from this page. Each release lists SHA-256
checksums to compare.

- **Mac:** open the app once and close the warning. Then go to System Settings,
  Privacy & Security, and choose **Open Anyway**.
- **Windows:** choose **More info**, then **Run anyway**.
- **Android:** allow your browser to install apps when the phone asks.
- **Linux:** allow the file to run, with `chmod +x SmolFlock-x86_64.AppImage`.

</details>

## Quick start

Prefer the command line, or want to see how it recovers? This takes two minutes.
You need [Dart](https://dart.dev/get-dart) 3.8 or newer, and no AI model.

```bash
git clone https://github.com/zamansheikh/smolflock.git
cd smolflock
dart pub get
dart run smolflock demo
```

## Connect your devices

On the same network, devices find each other by themselves. Under **Devices**, choose
**Lend this phone** or **Lend this computer**, and the others can use it. A lent phone
works in the background, rests when it is warm or not charging, and one tap takes it
back.

**Away from home?** Turn on **Connect over the internet** on each device. They then
meet at a relay, which passes on encrypted data that it cannot read. We run one for
everyone, and you can run your own with `smolflock relay`.
[How it works](docs/protocol.md#relay) · [Run a relay](docs/relay.md).

The app is in [`app/`](app), if you want to build it yourself with
[Flutter](https://docs.flutter.dev/get-started/install).

## Build your flock from the command line

**1. Install** on each computer, from the folder you cloned.

```bash
dart pub global activate --source path .
```

**2. Connect.** Start a flock on one device, then join it from the others with the
code it shows.

```bash
smolflock init
smolflock join XXXXX-XXXXX-XXXXX-XXXXX-XXXXX
```

**3. Lend a model.** Use any server with the OpenAI chat API, such as llama.cpp or
Ollama.

```bash
smolflock serve --url http://localhost:8080/v1
```

<details>
<summary>Use Ollama, or the model built into your Mac</summary>

Ollama:

```bash
smolflock serve --url http://localhost:11434/v1 --model your-model
```

A Mac with Apple Intelligence, with nothing to download:

```bash
swiftc -O -parse-as-library tools/apple-fm/main.swift -o tools/apple-fm/apple-fm
smolflock serve --cmd tools/apple-fm/apple-fm
```

</details>

**4. Put it to work.**

```bash
smolflock chat
smolflock run summarize letters/*.txt --out summaries.jsonl
smolflock run translate story.txt --param to=French
smolflock run classify reviews.txt --param labels="positive, negative, neutral"
smolflock run extract contacts.txt --param fields="name, city, email"
```

**5. Or build a team of experts.** Lend a math model on one device and a translator on
another. They do jobs together that none of them can do alone.
[How it works](docs/experts.md).

```bash
smolflock experts
smolflock team "7 boxes for 550 taka each: what do they cost? Tell Rina in Bengali."
```

Other devices are found automatically. Add `--url` or `--cmd` and the device you
are sitting at helps too.

## How it works

<p align="center">
  <img src="docs/assets/how-it-works.svg" alt="Your files are split into small jobs, shared between devices, checked, and joined into a result. A bad answer or a lost device sends the job to another device." width="100%">
</p>

- **Devices pull work.** Each takes its next job when it finishes the last, so
  fast devices naturally do more.
- **Every job has a lease.** A device that goes silent loses the job to another.
- **Skills travel with the job.** A device needs a model, and nothing else.
- **Experts have a stand-in.** If the translation phone leaves, a general model takes
  over.
- **Idle devices race the slowest job**, so one slow phone does not hold everyone
  up.

Read more: [architecture](docs/architecture.md) · [protocol](docs/protocol.md)

## What it is good at

| Great for a flock | Better on one strong model |
|---|---|
| Summarizing 200 documents | A long conversation |
| Labeling 5,000 reviews | One hard reasoning problem |
| Translating a book, paragraph by paragraph | Steps that each need the one before |
| Pulling names and dates out of letters | Work one device finishes in seconds |

Many small models do not add up to one giant one. What a flock gives you is
reach: more work, done privately, on hardware you have. It helps most when your
devices are similar. Next to a fast computer, one old phone adds little, and
[we measured that](docs/benchmarks.md).

## Private by design

- Only devices with your join code can connect.
- Connections are encrypted with X25519 and ChaCha20-Poly1305.
- A job is only text for a model. It is never run as code.
- File names stay on your device.
- Pictures and links in an answer are never loaded.
- Once a day, the app asks GitHub if there is a new version. It sends nothing about
  you, installs nothing on its own, and you can turn it off.
- A harmful answer can be reported. We then get that answer, and your question if you add
  it. Nothing is sent unless you tap Send. [Privacy policy](https://smolflock.zamansheikh.com/privacy/)
- Nothing is looked up on the web until you allow it, and you always see what was
  searched for.
- Over the internet, a relay sees that devices meet and how much they send, but not
  what.

A device that works on a job can read that job, so add only devices you trust. The
encryption design has not been independently audited yet. Details and limits are in
[SECURITY.md](SECURITY.md).

## Where we are

SmolFlock is young and moving quickly.

| Part | Status |
|---|---|
| Chat, with answers from the strongest device | ✅ Ready |
| Sharing work, recovery, checks and retries | ✅ Ready |
| Joining by code, finding devices, encryption | ✅ Ready |
| Connecting over the internet | ✅ Tested, new |
| Looking things up in Wikipedia | ✅ [Measured](docs/benchmarks.md#looking-things-up), new |
| Summarize, translate, classify, extract | ✅ Ready |
| Simplify hard texts | 🧪 New. Good in English with Qwen3.5 2B, other languages need testers |
| Proofread | 🧪 New. Good in English, in Bengali only Gemma 4 E2B finds mistakes |
| Quiz questions from a text, change the tone of a text | 🧪 New, needs testers |
| [Teams of experts](docs/experts.md) | ✅ [Measured](docs/benchmarks.md#a-real-team-of-experts), tried with a Pixel 6 and a Mac, needs testers with several phones |
| Mac app | ✅ Tested |
| Windows app | 🧪 Installs and starts in automated tests, needs testers |
| macOS command line, with the built-in Apple model | ✅ Tested |
| Linux app | ✅ Tested in a container with a real model, needs testers on real desktops |
| Updating itself | ✅ Tested on Mac, Windows, Android and Linux, new |
| Android app, with a real model | ✅ Tested on a Pixel 6 |
| llama.cpp server | ✅ Tested |
| Ollama, LM Studio and similar servers | 🧪 Built for their API, needs testers |
| First [measurements on real devices](docs/benchmarks.md) | ✅ Published |
| Measurements with several phones | ⏳ Next |
| Android app on [Google Play](https://play.google.com/store/apps/details?id=com.silifton.smolflock) | ✅ Early access, open to everyone |
| iPhone app | 🧪 Works on the simulator, needs testers with a real iPhone. For now you [build it yourself](app/README.md#iphone) |

## Where this is going

Good AI should not depend on who can afford a data center. Small models get better
every month, and powerful phones end up in drawers every day. We want to bring the
two together, so that a family, a classroom or a clinic can run useful AI on what
it already has, even with poor internet.

We will get there in the open, and publish real measurements along the way,
including the ones where a flock loses. [The first ones are
here](docs/benchmarks.md). See also the [roadmap](docs/roadmap.md).

## Join the flock

- **Pick a [good first issue](https://github.com/zamansheikh/smolflock/labels/good%20first%20issue).**
  They are small and say where to look. Many
  [need no code](https://github.com/zamansheikh/smolflock/labels/no%20code%20needed).
- **Write a skill** or **add an expert.** Each is one small text file and needs no
  programming. Start here: [skills](docs/skills.md), [experts](docs/experts.md).
- **Test it** on your devices and tell us what broke.
- **Know on-device AI, networking or security?** We would love your help.

Read [CONTRIBUTING.md](CONTRIBUTING.md), and meet the people in
[CONTRIBUTORS.md](CONTRIBUTORS.md).

If you like the idea, a ⭐ helps other people find it.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/logo-dark.svg">
    <img src="docs/assets/logo-light.svg" alt="SmolFlock" height="56">
  </picture>
</p>

<p align="center">
  <sub><a href="LICENSE">Apache 2.0</a> · SmolFlock is not connected to FLock.io</sub>
</p>
