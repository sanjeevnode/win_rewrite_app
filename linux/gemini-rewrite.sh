#!/usr/bin/env bash
# Rewrite for Linux (X11)
# Bind this script to a hotkey (e.g. Ctrl+Alt+C) in your desktop
# environment's keyboard settings. When triggered, it copies the current
# selection, rewrites it via the Gemini API, and pastes it back in place.
#
# Requires: xdotool, xclip, curl, jq, libnotify (notify-send)
# Config:   ~/.config/gemini-rewrite/config
set -uo pipefail

CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/gemini-rewrite/config"
DEFAULT_MODEL="gemini-3.1-flash-lite"

note() { command -v notify-send >/dev/null && notify-send "Rewrite" "$1" || echo "Rewrite: $1" >&2; }

for dep in xdotool xclip curl jq; do
  command -v "$dep" >/dev/null || { note "Missing dependency: $dep"; exit 1; }
done

[ -f "$CONFIG" ] || { note "Missing config. Run install.sh or create $CONFIG"; exit 1; }
# shellcheck disable=SC1090
source "$CONFIG"
API_KEY="${API_KEY:-}"
MODEL="${MODEL:-$DEFAULT_MODEL}"
if [ -z "$API_KEY" ] || [ "$API_KEY" = "YOUR_API_KEY_HERE" ]; then
  note "Set API_KEY in $CONFIG"
  exit 1
fi

# Save current clipboard (may be empty)
SAVED="$(xclip -selection clipboard -o 2>/dev/null || true)"

# Copy the current selection
xclip -selection clipboard -i < /dev/null   # clear so we can detect the copy
xdotool key --clearmodifiers ctrl+c
sleep 0.25
TEXT="$(xclip -selection clipboard -o 2>/dev/null || true)"

if [ -z "${TEXT//[[:space:]]/}" ]; then
  printf '%s' "$SAVED" | xclip -selection clipboard -i
  note "No text selected."
  exit 0
fi

# Keep in sync with windows/rewrite.ahk and macos/gemini-rewrite.lua
PROMPT="Rewrite the text below in plain, natural English. Follow the ASD-STE100 Simplified Technical English rules:
- Use short sentences (20 words or fewer). Put one idea in each sentence.
- Use the active voice and simple verb tenses.
- Use common, simple words. Use the same word for the same thing every time.
- Do not use phrasal verbs, idioms, jargon, or semicolons.
- Remove fluff: filler words, repetition, and marketing words.
- Correct the grammar, spelling, and punctuation.
Keep the original meaning and every fact, name, number, and condition. Keep hedges such as may, might, and could. Do not add information.
Keep the paragraphs, line breaks, and lists of the original. Do not put each sentence on a new line.
Return only the rewritten text. Do not add comments, quotation marks, or markdown.

Text:
$TEXT"

BODY="$(jq -n --arg t "$PROMPT" '{contents:[{parts:[{text:$t}]}]}')"

# POST a request body; sets STATUS and JSON
gemini() {
  local resp
  resp="$(curl -sS --max-time 15 -w '\n%{http_code}' \
    -H "Content-Type: application/json" -H "x-goog-api-key: $API_KEY" \
    -d "$1" \
    "https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent" 2>/dev/null)"
  STATUS="${resp##*$'\n'}"
  JSON="${resp%$'\n'*}"
}

gemini "$(jq '. + {generationConfig:{thinkingConfig:{thinkingBudget:0}}}' <<<"$BODY")"
# Newer models answer 400 to thinkingBudget 0: retry once without it
if [ "$STATUS" = 400 ] && [[ "$JSON" != *API_KEY_INVALID* ]]; then
  gemini "$BODY"
fi
[[ "$JSON" == *API_KEY_INVALID* ]] && STATUS=401

restore() { printf '%s' "$SAVED" | xclip -selection clipboard -i; }

case "$STATUS" in
  200) ;;
  401|403) restore; note "Invalid API key (HTTP $STATUS)."; exit 1 ;;
  429)     restore; note "Quota or rate limit hit for $MODEL (HTTP 429). Wait, or pick another model."; exit 1 ;;
  000|"")  restore; note "Network error — check your internet connection."; exit 1 ;;
  *)       restore; note "Gemini API error (HTTP $STATUS): $(jq -r '.error.message // empty' <<<"$JSON" 2>/dev/null | cut -c1-150)"; exit 1 ;;
esac

OUT="$(printf '%s' "$JSON" | jq -r '.candidates[0].content.parts[0].text // empty')"
[ -n "$OUT" ] || { restore; note "Couldn't parse Gemini response."; exit 1; }

# Sanitize: strip markdown fences and one pair of wrapping quotes
OUT="$(printf '%s' "$OUT" | sed -e '1s/^```[a-zA-Z]*$//' -e '$s/^```$//' | sed -e '/./,$!d')"
OUT="$(printf '%s' "$OUT" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
case "$OUT" in
  \"*\") OUT="${OUT#\"}"; OUT="${OUT%\"}" ;;
  \'*\') OUT="${OUT#\'}"; OUT="${OUT%\'}" ;;
esac

# Paste the rewritten text over the selection, then restore the clipboard
printf '%s' "$OUT" | xclip -selection clipboard -i
xdotool key --clearmodifiers ctrl+v
sleep 0.5
restore
note "Rewritten ✓"
