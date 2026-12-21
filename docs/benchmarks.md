# Measurements

Real runs on real devices, including the results that do not flatter us. Please
add yours: [CONTRIBUTING.md](../CONTRIBUTING.md#report-numbers) says what to
include.

## One phone and one Mac, December 2026

**Work:** 40 jobs. Each summarizes one paragraph of 40 to 220 words in at most two
sentences. There were 14 different paragraphs, used in turn.

**Model:** Qwen3.5 0.8B, Q4_K_M, on both devices.

| | Phone | Computer |
|---|---|---|
| Device | Pixel 6 (2021), Android 17, charging | Mac with M5, 24 GB |
| Runtime | SmolFlock app, llama.cpp on the CPU | `llama-server`, on the GPU |

| Setup | Time for 40 jobs | Runs |
|---|---|---|
| Phone alone | 162 s | 122, 162, 180 |
| Mac alone | 11.9 s | 11.9, 12.6, 11.5 |
| Mac and phone | 10.5 s | 10.2, 10.5, 17.2 |

The table shows the middle run. Every one of these jobs passed its checks.

### What this tells us

- **An old phone can do useful work alone**: about one summary every three to four
  seconds, with nothing sent to a cloud.
- **Next to a fast computer, one old phone adds little.** It did 3 to 5 of the 40
  jobs. One of the three shared runs was slower than the Mac alone; we do not know
  why yet.
- **Phones slow down when they get warm.** The same work took 122 s at 31 °C and
  180 s at 37 °C.
- **Passing the checks is not the same as being right.** In a separate test with
  six short reviews, the 0.8B model on the phone labeled two neutral ones as
  positive. The checks accept any allowed label.

We expect a flock to pay off with several similar devices and no fast computer. We
have not measured that yet.

### Losing the phone

In a run of 40 jobs, the phone was taken back after 9 were finished. Its job moved
to the Mac and all 40 finished.

### Repeat it

```bash
llama-server -m Qwen3.5-0.8B-Q4_K_M.gguf --port 8099 -c 4096 --reasoning off
smolflock run summarize texts/*.txt --param sentences=2 --out results.jsonl
smolflock run summarize texts/*.txt --param sentences=2 --out results.jsonl \
  --url http://localhost:8099/v1
```

The first `run` uses only the phone. The second uses the Mac as well.

## Several similar phones

Not measured yet. This is the run
[issue #13](https://github.com/zamansheikh/smolflock/issues/13) asks for: the
flock is expected to pay off with several similar devices and no fast computer
in between. Nobody has measured that yet, so there are no numbers here, only
the run to do and an empty table waiting for them.

**You need** two or more phones of similar speed, each lent with the same
model, and a computer with the `smolflock` command. The computer only hands
out the work and does not need a model.

1. Lend each phone with the same model.
2. Run the same 40 or more texts three times with one phone, then with two,
   and so on:

   ```bash
   smolflock run summarize texts/*.txt --param sentences=2 --out results.jsonl
   ```

3. Let the phones cool down between runs. They get slower when they are warm.
4. Note the battery level of each phone before and after each count, and
   whether it was charging.

[`tools/bench-phones.sh`](../tools/bench-phones.sh) does the asking, the
cooling down and the bookkeeping: it stops and asks you to lend the next
phone, asks for the battery levels, runs each count three times by default,
and saves every full report plus `summary.jsonl` and a markdown table. If a run
used more or fewer phones than it should, the script stops and says so.

```bash
tools/bench-phones.sh \
  --phones "Pixel 6, Pixel 6" \
  --model "Qwen3.5 0.8B Q4_K_M" \
  --texts 'texts/*.txt'
# Add --dry-run to see the commands first. --help explains every option.
```

| Phones | Time for the workload (every run) | Median | Battery before -> after |
|---|---|---|---|
| 1 | not measured yet | | |
| 2 | not measured yet | | |

When you post your run on the issue, include the phones, the model and its
quantization, the command you ran, every full report (not just the median),
and the battery levels. Results where more phones do not help are just as
useful.

## Looking things up

**December 2026.** Chat with the web allowed. The models ran in `llama-server` on a Mac
with M5, Q4_K_M.

**Does the model know when to search?** 50 questions in five languages that we did not
look at while writing the instructions: 20 that need fresh facts, 20 that do not, and 10
follow-up questions such as "And how old is he?".

| Model | Right |
|---|---|
| Gemma 4 E2B | 47 of 50 |
| Qwen3.5 2B | 44 of 50 |

Qwen3.5 0.8B decided no better than a coin in an earlier test, so SmolFlock does not let
it search.

**Is the answer right?** 20 questions about the news, sports, politicians, products and
the date. We used many of them while building this, so expect somewhat worse results with
yours.

| Model | Right | Wrong | Found nothing useful |
|---|---|---|---|
| Gemma 4 E2B, with the text a computer gets | 18 | 0 | 2 |
| Qwen3.5 2B, with the shorter text a phone gets | 12 | 2 | 6 |

The small model mixed up facts that were next to each other: it named a version of
Android that was still being tested, and the final of another year. With 800 tokens of
text instead of 500 it made 4 such mistakes instead of 2. It sounds just as sure as when
it is right, so look at the sources.

**What it costs.** Reading the question and deciding took 0.1 to 0.2 seconds on the Mac,
and 6 to 8 seconds with Qwen3.5 2B on a Pixel 6, for every message. Searching took 1 to 3
seconds.

**A complete answer on a Pixel 6**, with Qwen3.5 2B, one run each, measured with 800
tokens of text. We have shortened it to 500 since then and not measured again.

| Question | First word | Finished |
|---|---|---|
| Needs the web | 44 s | 45 s |
| Does not need it, web allowed | 16 s | 19 s |
| Web turned off | 6 s | 20 s, a longer answer |

The first question after a while takes about 25 seconds more, because the phone loads the
model first. If a computer is in your flock, it answers instead, in a few seconds.

```bash
llama-server -m Qwen3.5-2B-Q4_K_M.gguf --port 8099 -c 4096 --reasoning off
dart run tools/search_decisions.dart http://localhost:8099/v1
```

## A calculator in the chat

**December 2026.** When a message asks for a sum, the model writes it down, the app works
it out exactly, and the model answers with the result. 16 questions with a sum, in English,
German, Spanish and Bengali, and 10 with numbers but no sum. The models ran in
`llama-server` on a Mac with M5, Q4_K_M.

| Model | Right results | Wrong results | Calculator when not needed |
|---|---|---|---|
| Gemma 4 E2B | 16 of 16 | 0 | 0 of 10 |
| Qwen3.5 0.8B | 13 of 16 | 2 | 0 of 10 |

Qwen3.5 0.8B mixed up "25% off" with "25%", and forgot brackets in an average. So, as for
searching the web, the chat lets only models above 900 MB decide. A message without a
number and a sign or word of arithmetic asks no model first, so it is not slower. A first
run found 13 of 16 with Gemma: the words for "percent" and "divided" were only there in
English and Bengali.

```bash
llama-server -m gemma-4-E2B-it-Q4_K_M.gguf --port 8099 -c 4096 --reasoning off
dart run tools/calculator_decisions.dart http://localhost:8099/v1
```

## A team of experts against one model

**December 2026.** Could three small experts on three devices do better than one general
model? Against the best model that runs on a computer: no. Against a general model that
fits on the same phones: yes, with these jobs, though partly because the translator is
the larger model.

The general model is Gemma 4 E2B (3.1 GB). The experts are Qwen2.5-Coder 1.5B,
Qwen2.5-Math 1.5B and TranslateGemma 4B (1.0 to 2.5 GB). All ran as Q4_K_M in
`llama-server` on a Mac with M5. We wrote the code and math tasks ourselves, so that no
model can know them.

**Each expert in its own field**

| Field | Gemma 4 E2B | The expert |
|---|---|---|
| 20 Python functions, 3 tries each, checked with tests | 52 of 60 | 28 of 60 |
| 32 math problems, 2 tries each | 54 of 64 | 51 of 64 |
| 60 sentences into Bengali (chrF, higher is better) | 49.7 | 46.2 |
| 30 sentences into Spanish (chrF) | 65.2 | 66.5 |

**Whole jobs.** 16 small office jobs, twice each. Each needs a calculation, a Python
function for the same rules, and a message in Bengali with the result. All three have to
be right. The times for several devices are calculated from the steps, without a network.

| Who does it | Whole job right | One device | Several devices |
|---|---|---|---|
| Gemma alone, in one answer | 32 of 32 | 14.8 s | |
| Gemma in three separate steps | 19 of 32 | 13.5 s | 8.2 s |
| Gemma in three steps, each sees the job and the earlier results | 32 of 32 | 15.5 s | 15.1 s |
| Experts in three separate steps | 12 of 32 | 5.9 s | 5.0 s |
| Experts in three steps, each sees everything | 14 of 32 | 13.4 s | 12.7 s |
| Gemma plans, Gemma works | 15 of 32 | 12.6 s | 10.8 s |
| Gemma plans, experts work | 12 of 32 | 9.7 s | 8.8 s |

- **Splitting a job loses what connects it.** The manager often left out prices and rules
  that the next one needed. With everything in view, Gemma made no mistake.
- **The experts were weaker, not only different.** They are smaller, and two of them are
  from 2024. Newer or larger experts may do better; we have not tried.
- These jobs were easy for Gemma, so this test could show that a team is worse, but hardly
  that it is better.

**Against a model for phones.** Many phones cannot run Gemma 4 E2B. The general model we
recommend for them is Qwen3.5 2B (1.3 GB).

| | Qwen3.5 2B | Experts |
|---|---|---|
| Python functions | 24 of 60 | 28 of 60 |
| Math problems | 43 of 64 | 51 of 64 |
| Into Bengali (chrF) | 33.2 | 46.2, with a model twice as large |
| Into Spanish (chrF) | 61.5 | 66.5, with a model twice as large |
| Whole jobs, everything right | 0 of 32 alone, 5 of 32 in steps | 14 of 32 |
| Whole jobs, only number and function | 12 of 32 alone, 7 of 32 in steps | 14 of 32 |

Alone, it often wrote the message in English instead of Bengali, which explains most of
the zero. Without the message, the experts are only a little ahead.

**Several devices that vote.** The same 32 math problems, with the same model on every
device. The answer that most of them give wins.

| | Right |
|---|---|
| Gemma, one answer | 138 of 160 (86%) |
| 3 times Gemma | 29 of 32 (91%) |
| 5 times Gemma | 30 of 32 (94%) |
| 3 times Gemma and 2 times the math expert | 30 of 32 (94%) |

All five gave the same answer to 23 of the 32 problems, and all 23 were right. So a vote
does not only help a little, it also shows **which answers to trust**. 32 problems of 8
kinds are few, so take this as a hint and not as proof.

First we also counted correct Bengali messages as wrong when they used other words than
ours, and moved the limit (chrF 40 instead of 50). It changed only the first row, from 25
to 32.

The programs are in [`tools/experts`](../tools/experts).

## A real team of experts

**December 2026.** In the test above, a person had split the jobs. Here the flock does
everything itself with `smolflock team`: Qwen3.5 2B plans, three experts work, and the
results are checked. Four pretend phones ran on a Mac with M5, with real connections
between them, so the answers are like those of phones, but the times are not.

**Planning.** 30 jobs that we wrote before we tried them, from "Who wrote Hamlet?" to jobs
with three parts.

| Planner | Plans that make sense |
|---|---|
| Qwen3.5 2B | 27 of 30, and 28 after two simple rules |
| Gemma 4 E2B | 24 of 30 |
| Qwen3.5 0.8B | 12 of 30: too small to plan |

**Bengali word problems.** 18 problems, twice each. The math expert knows no Bengali, so
the translator puts each problem into English for it, and the answer back into Bengali.

| Who does it | Right |
|---|---|
| The math expert alone | 0 of 36 |
| Qwen3.5 2B alone | 25 of 36 |
| The team | 34 of 36 |

This is what we hoped for: together they do something that none of them can do alone.

**Whole jobs.** The same 16 jobs as above, twice each.

| Who does it | Whole job right |
|---|---|
| Qwen3.5 2B alone | 0 of 32 |
| Experts, split by a person | 14 of 32 |
| The team, first version | 11 of 32 |
| The team, now | 15 of 32 |
| Gemma 4 E2B alone, on a computer | 32 of 32 |

- **More than half still go wrong.** The weak part is the code expert (18 of 32), then the
  calculation (25) and the message (25).
- The zero of Qwen3.5 2B is mostly because it wrote the message in English. Without the
  message it had 12 of 32 right, and the team has 15.
- Between the first and the last version we looked at the mistakes in these jobs, although
  we tried our changes on other ones. New jobs would be a fairer test.
- It took 13 to 20 seconds per job on the Mac.

**With a real phone.** A Pixel 6 and a Mac on the same Wi-Fi, one run each, so these are
only a first impression.

| What the Pixel 6 did | Time |
|---|---|
| The math in four jobs, while the Mac planned and translated | 21 to 26 seconds per job |
| Planning and translating, while the Mac did the math | 23 seconds, or 35 if its model was not loaded yet |

All of these answers were right. Planning alone takes such a phone about 19 seconds. That
is why the app only plans when the words of a question hint at an expert.

```bash
python3 tools/experts/team.py smolflock team --json
python3 tools/experts/bengali.py smolflock team --json
dart run tools/team_plans.dart http://localhost:8080/v1
```
