# Writing a skill

A skill is one folder with one `skill.yaml`. It holds no code.

```yaml
name: classify                 # the same as the folder
description: Give each line one label from your own list.

system: You answer with one label and nothing else.
prompt: |
  Choose the label that fits this text best.
  Labels: {{labels}}

  {{input}}

params:
  labels:                      # no default, so the user must give it

split: lines
temperature: 0
max_tokens: 20
checks:
  - one_of: "{{labels}}"
```

Try it before you share it:

```bash
smolflock run classify reviews.txt --skills my-skills --param labels="good, bad"
```

## Fields

| Field | Default | Meaning |
|---|---|---|
| `name`, `description` | required | Name: a-z, 0-9 and dashes |
| `prompt` | required | Must contain `{{input}}` |
| `system` | empty | General instructions for the model |
| `ability` | `general` | Which [expert](experts.md) should do it, such as `translate` |
| `params` | none | Values the user can set, used as `{{name}}` |
| `split` | `none` | `none`, `lines`, `paragraphs` or `words` |
| `max_words` | 600 | Size of a piece for `split: words` |
| `join` | new line | What to put between the answers |
| `finish` | none | A second prompt that merges the answers for one file |
| `max_tokens` | 512 | Longest answer |
| `temperature` | 0.2 | 0 for exact work, higher for creative work |
| `checks` | none | Rules every answer must pass |

## Checks

An empty answer always fails. You can add:

| Check | Passes when the answer |
|---|---|
| `max_words: 60` | has at most 60 words |
| `min_words: 5` | has at least 5 words |
| `max_ratio: 1.5` | is at most 1.5 times as long as the text it got |
| `min_ratio: 0.5` | is at least half as long as the text it got |
| `one_of: "good, bad"` | is exactly one of these |
| `json` | is valid JSON |
| `json_keys: "name, city"` | is a JSON object with these keys |
| `matches: "^\\d+$"` | matches this regular expression |
| `not_matches: "I cannot"` | does not match it |

The length is counted in letters and signs without spaces, so it works for Chinese and
Thai too. A text of fewer than 40 of them, such as a heading, is not compared.

## What makes a good skill

- **Each piece can be done alone.** If piece 5 needs the answer to piece 4, a
  flock cannot help.
- **A bad answer can be spotted.** The stricter the check, the more the flock can
  fix on its own.
- **It works on a small model.** Short, direct instructions. Say what to reply
  with and what to leave out.
