# Contributing

Thank you for helping. Small contributions are welcome, and so are questions.

## Find something to do

- [Good first issues](https://github.com/zamansheikh/smolflock/labels/good%20first%20issue)
  are small and say where to look.
- [No code needed](https://github.com/zamansheikh/smolflock/labels/no%20code%20needed)
  is for testers, translators and writers.

Write a comment in the issue before you start, so that two people do not do the same
work. If you have not heard back after a few days, just go ahead.

## Your first pull request

1. Fork the repository and clone your fork.
2. Make a branch: `git switch -c my-change`.
3. Make your change and run the checks below.
4. Commit, push to your fork, and open a pull request against `main`.

You may use AI tools. You are still responsible for what you send: read it, try it, and
be able to explain it.

## Add a skill (no programming needed)

1. Copy `skills/classify` to `skills/your-skill`.
2. Edit `skill.yaml`. [docs/skills.md](docs/skills.md) explains every field.
3. Try it on a real small model and paste an example of the result into your
   pull request. Include one that went wrong, if you saw any.

## Add an expert (no programming needed)

Do you know a small model that is good at something? Describe it in one text file.
[docs/experts.md](docs/experts.md) explains how, and how to measure it.

## Change the code

```bash
dart pub get
dart format bin lib test
dart analyze
dart test
```

All of these must be clean. Please:

- add a test that fails without your change;
- keep one topic per pull request;
- open an issue first for anything that changes the protocol or encryption.

For the Android app, do the same in `app/` with `flutter analyze` and
`flutter test`. [app/README.md](app/README.md) explains its parts.

## Connect a new model runtime

Implement `Engine` in `lib/src/engine.dart`. It has a name and one method.

## Report numbers

Claims about speed or quality need the device names, the model and its
quantization, the command you ran and the full report. Results where the flock
loses are just as useful.

## Be kind

Treat people with respect. Maintainers remove comments that do not.
