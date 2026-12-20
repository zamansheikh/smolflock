# Protocol, version 1

This may still change in any 0.x release.

## Join code

15 random bytes, written as 24 characters of
[Crockford base32](https://www.crockford.com/base32.html) and one check
character. From these bytes, HMAC-SHA256 with a fixed label derives:

| Label | Use |
|---|---|
| `smolflock/1 psk` | Pre-shared key for connections |
| `smolflock/1 beacon` | First 8 bytes: the public tag of the flock |
| `smolflock/1 relay` | First 16 bytes: the room on a relay |
| `smolflock/1 check` | Low 5 bits of the first byte: the check character |

## Discovery

Every 2 seconds a worker sends this JSON by UDP to port 47474, to the multicast
group 239.255.77.77 and to the broadcast address:

```json
{"smolflock": 1, "tag": "9f2c...", "id": "a81b...", "port": 47475}
```

The id is random and new each time the worker starts. The tag stays the same, so
someone on the same network can see that a flock is there, but not its name or
join code. Announcements are not signed: a fake one only leads to a connection
that fails.

## Connection

TCP. Every frame is a 4-byte big-endian length followed by that many bytes.

1. Each side sends `0x01` and a fresh 32-byte X25519 public key. Until the keys
   are agreed, a frame may be at most 64 bytes.
2. Both compute

   ```text
   transcript = SHA-256("smolflock/1" || dialer key || accepter key)
   keys       = HKDF-SHA256(secret = X25519 result,
                            salt   = pre-shared key,
                            info   = transcript,
                            length = 64)
   ```

   The first 32 bytes encrypt what the dialer sends, the rest what the accepter
   sends.
3. Every later frame is ChaCha20-Poly1305: the ciphertext, then the 16-byte tag.
   The nonce is 4 zero bytes and a 64-bit big-endian counter that starts at 0 in
   each direction. Plaintext is at most 4 MiB.

A frame that does not decrypt ends the connection. This covers a wrong join code
as well as changed, repeated, missing and reordered frames.

## Messages

JSON objects. Unknown types are ignored.

| Message | From | Fields |
|---|---|---|
| `hello` | asker, then worker | worker adds `id`, `name`, `engine`, `slots`, since 0.2 `computer`, `chat` and `model_bytes`, and since 0.4 [`experts`](#experts) |
| `job` | asker | `id`, `system`, `prompt`, `max_tokens`, `temperature`, `seed`, `lease_ms`, and since 0.4 `template_args` |
| `chat` | asker | `id`, `messages` (each with `role` and `text`), `max_tokens`, `temperature`, `lease_ms` |
| `text` | worker | `id`, `text`: the next piece of a chat answer |
| `end` | worker | `id`: the chat answer is complete |
| `alive` | worker | `id`; sent three times per lease |
| `answer` | worker | `id`, `text`, `tokens` (0 if unknown), `ms` |
| `failed` | worker | `id`, `reason` |
| `busy` | worker | `id`; not now, ask again later |
| `cancel` | asker | `id` |

A worker does nothing for a connection before it has read a valid `hello`. Job
ids are plain counters, so file names never leave the asker.

### Experts

A worker that knows what its model is good at says so in its `hello`:

```json
{"name": "qwen2.5-math", "description": "...", "abilities": {"math": 80},
 "system": "...", "prompt": "{{task}}", "result": ["\\boxed{", "}"],
 "languages": ["en", "zh"]}
```

The fields are those of [`expert.yaml`](experts.md). The asker fills in the prompt and
sends an ordinary `job`, with `template_args` if the model needs values for its chat
template. A device without `experts` counts as a general model. One whose experts are not
general leaves out `chat`, so that nobody chats with a translator. At most 16 experts are
read, and texts longer than 4,000 characters are ignored.

## Relay

Devices that cannot reach each other directly meet at a relay. Each opens a WebSocket
to

```text
wss://<relay>/v1/<room>/<device id>
```

The room comes from the join code, as 32 hexadecimal digits, and the device id is 16
random ones. The relay connects devices in the same room and keeps nothing.

Text frames are JSON. A device says whether it accepts work, and the relay tells
everyone in the room which devices do:

```json
{"serving": true}
{"serving": ["a81b0c..."]}
```

Binary frames carry connections between two devices: one byte for the type (0 open,
1 data, 2 close), 8 bytes for the other device, 8 random bytes for the stream, and up
to 64 KiB of data. The relay replaces the receiver by the sender and passes the frame
on.

Inside such a stream runs exactly the same [connection](#connection) as on a local
network, with its handshake and encryption. So the relay, or anyone who learns the
room, can disturb a connection but not read, change or join it.

**What a relay can see:** the internet addresses of the devices, which of them meet,
when, and how much they send.
