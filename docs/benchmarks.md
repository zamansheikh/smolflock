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
and saves every full report plus `summary.jsonl` and a markdown table.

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
