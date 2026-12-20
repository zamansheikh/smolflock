# Making a release

1. Set the version in `pubspec.yaml`, `app/pubspec.yaml`, `CHANGELOG.md` and the download
   links in `website/index.html`. A test fails if the website offers another version.
2. Run all tests on your own computer. GitHub's machines are for what we cannot try here.
3. Push a tag such as `v0.1.0`. GitHub builds the installers, installs and updates the
   Windows one, and makes a **draft** release with the files and their checksums. Nobody
   sees it until you publish it. To get installers without a release, start the workflow
   "Installers" by hand.
4. Try the files of the draft on a real Mac and a real Windows PC. If something is wrong,
   delete the draft and its tag, and start again.
5. Build the Android app on the computer that has the release key, with
   `app/packaging/android/build_apk.sh`. Raise the number after the `+` in the version of
   `app/pubspec.yaml` each time, or phones and Macs refuse the update.
6. Download the files of the draft into a folder, add the APK, and sign the announcement:

   ```bash
   dart run tools/sign_release.dart <folder> <file with the update key>
   ```

   Add the APK, `update.json` and `appcast.xml` to the draft, and the checksum of the APK
   to `SHA256SUMS`. Without `update.json`, nobody is told about the release.
7. Publish the release. From this moment on, the apps offer it, so do not exchange its
   files any more.
8. Run `deploy/website.sh`, so that the website offers it.

## Google Play

`app/packaging/android/build_store.sh` builds the file for Google Play. It does not update
itself, because Google does that and forbids anything else. Texts, pictures and the answers
for Google's forms are in [`store/play`](../store/play).

The APK on GitHub and the app from Google Play have the same ID, so a phone can only have
one of them. Google signs its version with its own key, so nobody can change from one to the
other without removing the app and its chats first.

Reports of harmful answers arrive at a small service of their own:
`deploy/smolflock-reports.service`.

## Updates

The apps read `update.json` from the latest release. It holds the version, what is new
(the points of `CHANGELOG.md`) and the checksum of each download, and is signed with an
Ed25519 key. The Mac app uses the same key with [Sparkle](https://sparkle-project.org),
which reads `appcast.xml`.

**Never lose that key and never share it.** Without it, no installed app can be updated
again. If you publish apps from your own copy of this project, make your own key with
`tools/sign_release.dart new-key`, and put its public part into `lib/src/update.dart` and
`app/macos/Runner/Info.plist`.

GitHub tries a real update on Windows for every release, with
`app/packaging/windows/try_update.ps1`.

## Signing

Without a certificate, Mac and Windows warn people before the first start.

- **Mac:** needs a "Developer ID Application" certificate from the paid Apple
  Developer Program. `app/packaging/macos/build_dmg.sh` signs and notarizes when
  `SIGN_IDENTITY` and `NOTARY_PROFILE` are set.
- **Windows:** needs a code signing certificate or a signing service. The installer
  script does not sign yet.

- **Android:** every release must be signed with the same key. The script stops if the
  key is another one. GitHub does not have the key.

Never put a key, a certificate or its password into this repository.
