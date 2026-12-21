# Roadmap

Each step has to prove something before the next one starts.

1. **Core** (0.1, done): devices find each other, share work and recover.
2. **Android app** (done, early access on [Google Play](https://play.google.com/store/apps/details?id=com.silifton.smolflock)): lend a phone by
   scanning the join code. It works in the background and rests when it is hot or not charging.
3. **Measurements** ([started](benchmarks.md)): five similar devices against one,
   with the same model. Time, quality and battery. We publish the results whichever
   way they go.
4. **Chat and internet connections** (0.2, done).
5. **Website**, and a small server for news and optional crash reports. It will never
   see chats or files.
6. **Groups that trust each other**, such as a school or a club.
7. **Computing power for public projects.** People could lend devices to public work,
   such as translating free schoolbooks. Private chats never go to strangers. This
   needs answers to hard questions about cheating and abuse first.
8. **[Experts](experts.md)** (started): each device is good at something else, and they do a
   job together, in the chat and on the command line. Next are measurements with
   several phones, at least two copies of each expert, and answers that several devices vote on. Later, many small additions (LoRA)
   to one shared model could give a single phone several experts.
9. **Tools** (started): the model looks things up in Wikipedia when it needs to, and a
   calculator works out sums exactly. Next are helpers such as the weather, so it never
   has to guess.
10. **iPhone app** (started): lending while the app is open. It works on the simulator. Next
    are a real iPhone, and Apple's permission to find other devices on the network.
11. **Big models on many small devices** ([research](https://github.com/zamansheikh/smolflock/issues/24)):
    a model that fits on none of the devices, such as a 200 GB model on hundreds of
    phones, with answers in seconds. Done the simple way, a 300-word answer would take
    hours, so we hunt for ways around that: shorter chains, more copies, models that use
    only part of themselves for each word, and a small model that guesses ahead. First
    steps: a Mac and a phone measured over USB and Wi-Fi, and the app can load llama.cpp's
    RPC module ([how far it is](split-models.md)).

## Not planned

Cryptocurrency or tokens, sending private work to strangers, and training models. The
reasons are in [architecture.md](architecture.md).
