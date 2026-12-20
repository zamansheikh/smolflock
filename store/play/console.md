# Publishing SmolFlock on Google Play

Everything Google asks for, in the order of Play Console. The file to upload is made by
`app/packaging/android/build_store.sh`.

| | |
|---|---|
| App name | SmolFlock: Private Offline AI |
| Package | `com.silifton.smolflock` |
| Category | Productivity |
| Free or paid | Free, no ads, no purchases |
| Contact | hello@silifton.com |
| Website | https://smolflock.zamansheikh.com |
| Privacy policy | https://smolflock.zamansheikh.com/privacy/ |

Texts are in [`listing`](listing), in English and Bengali. Pictures are in
[`graphics`](graphics).

## 1. The signing key

Google signs the app that people get from Google Play, **with its own key**. That was chosen
for the first release and cannot be changed once it is live. The APK on GitHub is signed
with our key, so nobody can change between the two without removing the app first.

Our key still signs the file that we upload. The keystore and its passwords are where all
our signing keys are. They never belong into this repository.

## 2. App content

**Privacy policy:** the address above.

**App access:** all functionality is available without special access. Add this note for
the reviewers:

> No account is needed. Tap Start, then "Choose a model" and pick "Qwen3.5 0.8B" (533 MB,
> the smallest). When the download is finished, you can chat. The models run on the phone,
> so the first answer takes a few seconds. To report an answer, tap the flag below it.
> "Lend this phone" on the Devices page starts the foreground service.

**Ads:** no.

**Content rating:** contact hello@silifton.com, category "All other app types". The questions ask
what the app *can* show, and an AI can write about many things, so answer honestly:

| Question | Answer |
|---|---|
| Rating-relevant content inside the app package | No |
| Users exchange content with other users | No, only with their own devices |
| Content that is not part of the download (AI texts, Wikipedia) | Yes |
| Violence | Yes, only mentioned in text, not the purpose |
| Sexual material | No, the app refuses it |
| Offensive language | Yes: minor, moderate and strong words are possible. Discriminatory: no |
| Drugs | Yes, only mentioned in text, not the purpose |
| Selling age-restricted things, location, purchases, rewards, browser, news | No |

The result is Teen, 12+ or 14+, depending on the country.

**Pictures made with AI:** the icon and the feature graphic. The screenshots are real.

**App signing key:** Google's own.

**Target audience:** 18 and over. The app is not made for children.

**News app, COVID-19, government, financial features, health:** no.

**Data safety**

| Question | Answer |
|---|---|
| Does the app collect or share user data? | Yes, only reports that people send |
| Is all data encrypted in transit? | Yes |
| Can users ask for deletion? | Yes, by email. Reports are also deleted after 90 days |
| Which data | Messages → Other in-app messages. App activity → In-app search history (Wikipedia, if it is on). Device or other IDs (handled only for a moment) |
| Collected or shared | Collected, not shared |
| Processed only for a moment | No |
| Required or optional | Optional: people choose to send it |
| Why | App functionality; Fraud prevention, security and compliance |

Why nothing else: chats stay on the phone. Between a person's own devices they are
encrypted end to end, and the relay keeps nothing and cannot read them.

**Advertising ID:** not used.

**Foreground service:** type **Connected device**, task **Continuous data transfer to an
external device**. It appears once a release with the app file exists. Google wants a video that
shows the pairing inside the app and then the two devices working together, not only system
settings: [`graphics/lending.mp4`](graphics/lending.mp4), on YouTube as "Unlisted" at
https://youtu.be/ac9WACCFy9M.

If Google asks for words:

> *What it does:* The user taps "Lend this phone". From then on, their own other devices,
> which share a secret code, can send this phone text to process with the AI model on it,
> over the local network or an encrypted connection. A notification shows that it is
> running and has a Stop button. It ends when the user stops it or closes the app.
>
> *If it were delayed or interrupted:* The person's other device is waiting for the answer at
> that moment. Without the service, Android closes the connection as soon as the screen
> turns off, and the answer is lost.

**AI-generated content:** SmolFlock is a chatbot, so Google's policy for it applies. People
can report an answer without leaving the app (the flag below each answer), and the models
are told to refuse hateful, sexual and violent texts. Read the reports from time to time:

```bash
ssh <server> 'cat /var/lib/private/smolflock-reports/*.json'
```

## 3. Release

The first release goes to **Open testing**, in all countries. Play shows the app as "Early
access" and anyone can join. Testers write to https://github.com/zamansheikh/smolflock/issues.
The signing key cannot be changed after this release.

What is new (at most 500 characters for each language). Play drops a language that has no
saved store listing, so save that listing first:

```
<en-US>
Early access: your own AI, on your own phone. Free, private and without internet.

• Chat offline in many languages
• Connect your other devices with a code
• Give each device a talent: one does the math, another one translates, and they answer together

Something wrong or missing? Please tell us.
</en-US>
<bn-BD>
আর্লি অ্যাক্সেস: নিজের ফোনেই নিজের AI। ফ্রি, ব্যক্তিগত, ইন্টারনেট ছাড়াও চলে।

• অনেক ভাষায় অফলাইনে কথা বলুন
• একটা কোড দিয়ে অন্য ডিভাইস যোগ করুন
• একেক ডিভাইসকে একেক কাজে দক্ষ করুন: একটা অঙ্ক করবে, আরেকটা অনুবাদ, আর তারা মিলে উত্তর দেবে

কোনো সমস্যা পেলে আমাদের জানান।
</bn-BD>
```

## 4. Each update

1. Raise both numbers in `app/pubspec.yaml`, such as `0.4.2+6`.
2. Run `app/packaging/android/build_store.sh` and upload the file.
3. If the app sends or stores something new, change the privacy policy and these answers
   first.
