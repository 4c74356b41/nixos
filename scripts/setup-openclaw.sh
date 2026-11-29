#!/usr/bin/env bash
set -euo pipefail
umask 077

unit=openclaw-gateway.service
state_dir="$HOME/.openclaw"
config_file="$state_dir/openclaw.json"
env_file="$state_dir/.env"
token_file="$state_dir/telegram-token"

read_secret() {
    read -r -s -p "$1 (Enter keeps the current value): " "$2"
    printf '\n' >&2
}

groq_key=
case $# in
    0) ;;
    2)
        if [[ $1 != --groq-key-file ]]; then
            printf 'Usage: %s [--groq-key-file PATH]\n' "$0" >&2
            exit 2
        fi
        IFS= read -r groq_key < "$2"
        ;;
    *)
        printf 'Usage: %s [--groq-key-file PATH]\n' "$0" >&2
        exit 2
        ;;
esac

systemctl --user cat "$unit" >/dev/null
read_secret 'Telegram bot token' telegram_token
read_secret 'OpenRouter API key' openrouter_key
read_secret 'Google AI Studio key' gemini_key
if [[ $# == 0 ]]; then
    read_secret 'Groq API key' groq_key
fi
read -r -p 'Sign in to Codex now? [y/N] ' sign_in_codex

if [[ -z $telegram_token && ! -s $token_file ]]; then
    printf '%s\n' 'Enter a Telegram bot token for the initial setup.' >&2
    exit 1
fi

install -d -m 700 "$state_dir"
work_dir=$(mktemp -d "$state_dir/.setup.XXXXXXXX")
restart_gateway=false
cleanup() {
    rm -rf -- "$work_dir"
    if "$restart_gateway"; then
        systemctl --user start "$unit"
    fi
}
trap cleanup EXIT

systemctl --user stop "$unit"
restart_gateway=true

if [[ -n $telegram_token ]]; then
    printf '%s\n' "$telegram_token" > "$work_dir/telegram-token"
    mv -fT -- "$work_dir/telegram-token" "$token_file"
fi

if [[ -n $openrouter_key || -n $gemini_key || -n $groq_key ]]; then
    if [[ -f $env_file ]]; then
        awk -v router="${openrouter_key:+1}" -v gemini="${gemini_key:+1}" -v groq="${groq_key:+1}" '
            router && /^[[:space:]]*(export[[:space:]]+)?OPENROUTER_API_KEY[[:space:]]*=/ { next }
            gemini && /^[[:space:]]*(export[[:space:]]+)?GEMINI_API_KEY[[:space:]]*=/ { next }
            groq && /^[[:space:]]*(export[[:space:]]+)?GROQ_API_KEY[[:space:]]*=/ { next }
            { print }
        ' "$env_file" > "$work_dir/env"
    fi
    {
        if [[ -n $openrouter_key ]]; then printf 'OPENROUTER_API_KEY=%s\n' "$openrouter_key"; fi
        if [[ -n $gemini_key ]]; then printf 'GEMINI_API_KEY=%s\n' "$gemini_key"; fi
        if [[ -n $groq_key ]]; then printf 'GROQ_API_KEY=%s\n' "$groq_key"; fi
    } >> "$work_dir/env"
    mv -fT -- "$work_dir/env" "$env_file"
fi
unset telegram_token openrouter_key gemini_key groq_key

codex_status=0
if [[ $sign_in_codex == [yY] || $sign_in_codex == [yY][eE][sS] ]]; then
    if [[ ! -s $config_file ]]; then
        systemctl --user start "$unit"
        systemctl --user stop "$unit"
    fi
    openclaw models auth login --provider openai --method oauth || codex_status=$?
fi

systemctl --user start "$unit"
restart_gateway=false
openclaw channels status --channel telegram --probe
jq -r '
    "Default model \(.agents.defaults.model.primary)",
    "Claude runtime \(.agents.defaults.models["anthropic/*"].agentRuntime.id)",
    (if .agents.defaults.modelPolicy.allow | index("openai/gpt-6-astra") != null then
        "Codex model openai/gpt-6-astra"
     else empty end),
    (.models.providers.groq.models[]? | "Groq model groq/\(.id)")
' "$config_file"
exit "$codex_status"
