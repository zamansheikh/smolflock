# Splitting one model over several devices

A model that fits on no single device can still run when every device holds some of its
layers. llama.cpp does this with RPC: one device asks, the others are workers. This page
says what works in SmolFlock so far. The mission behind it is
[#24](https://github.com/zamansheikh/smolflock/issues/24).

## In the app

The app runs models with [llamadart](https://pub.dev/packages/llamadart), which has no
RPC built in. llama.cpp can load RPC as a separate module, though, and llamadart uses RPC
devices first once they are registered
([#35](https://github.com/zamansheikh/smolflock/issues/35)).

- `app/packaging/rpc/build_module.sh` builds the module from the llama.cpp version of
  llamadart (v1.1.1), for macOS and Android, and a worker for macOS to try it with.
- `app/lib/rpc.dart` loads the module and adds a worker by its address.
- `app/tool/rpc_probe.dart` loads a model with and without a worker, and measures it.

On Android, llamadart's bundle already has the `libggml-base.so` the module needs. On a
Mac, llamadart puts everything into one library, so the module brings its own copy of
the base library. Both are the same version.

Nothing in the app uses this yet. RPC has **no password and no encryption**: anyone who
reaches a worker can use it. So `rpc.dart` only takes addresses of the device itself and
of private networks, and the next step is to carry RPC inside the encrypted connections
that devices of a flock already have.

## Measurements

**On one Mac with M5**, December 2026: Qwen3.5 0.8B in the app, through llamadart, with a
worker of llama.cpp v1.1.1 on the same Mac. 3 answers of 128 tokens.

| Setup | Tokens per second |
|---|---|
| The app alone | 147 |
| The app with a worker on the same Mac | 110 to 129 |

180 MB went to the worker: the layers it holds, and the data for each token. A worker on
the same computer only shows that it works; it cannot be faster.

**A Mac and a Pixel 6 over Wi-Fi**, with llama.cpp's own tools, in
[#34](https://github.com/zamansheikh/smolflock/issues/34#issuecomment-7909378538):

| Model | Mac alone | Split over USB | Split over Wi-Fi | Data per token |
|---|---|---|---|---|
| Qwen3.5 0.8B | 161 tokens/s | 15.0 | 11.2 | 177 KB |
| Gemma 4 E2B | 69 tokens/s | 2.6 | 1.4 | 5,558 KB |

What this means:

- Splitting a model that fits on one device makes it much slower. It only makes sense
  for a model that fits on none.
- Each token costs about three round trips per worker, because the asking device talks
  to every worker in turn. Wi-Fi adds about 23 ms per token with Qwen.
- The model matters more than the network. Gemma 4 E2B sends 31 times more data per
  token than Qwen, because of its large per-token tables.

## Next

1. Try the module in the Android app with a worker on another device.
2. Carry RPC inside the flock's encrypted connections, so that it never listens openly.
3. Fewer round trips: a chain of devices instead of a star, and a small model that
   guesses several tokens ahead, which gave about 2.1 tokens per trip.
