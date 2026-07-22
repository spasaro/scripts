#!/usr/bin/env bash

set -euo pipefail

CYAN='\033[0;36m'
CYAN_BOLD='\033[1;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
WHITE='\033[1;37m'
GRAY='\033[0;90m'
PINK='\033[38;5;213m'
NC='\033[0m'

FLOW=''
NOVA=''
SPEC=''
USER_ARG=''
GREP_PATTERN=''
COMMAND=''
SPEC_ROOT="/Users/dariospasaro/Desktop/tuneCore/tc-www/spec/e2e/tests/tc-www"

LAST_NOVA_FILE="$HOME/.qa-last-nova"
LAST_SPEC_FILE="$HOME/.qa-last-spec"
LAST_USER_FILE="$HOME/.qa-last-user"
LAST_GREP_FILE="$HOME/.qa-last-grep"

print() {
  printf "${CYAN}%s${NC}\n" "$1"
}

warn() {
  printf "${YELLOW}%s${NC}\n" "$1"
}

ok() {
  printf "${GREEN}%s${NC}\n" "$1"
}

error() {
  printf "${RED}%s${NC}\n" "$1"
}

has_fzf() {
  command -v fzf >/dev/null 2>&1
}

prompt_flow() {
  while true; do
    printf "\n${CYAN_BOLD}TEST RUNNER${NC}\n"
    printf "${GREEN} 1)${NC} no-users + headed\n"
    printf "${GREEN} 2)${NC} no-users + headed + trace\n"
    printf "${GREEN} 3)${NC} no-users + headless\n"
    printf "${GREEN} 4)${NC} no-users + headless + trace\n"
    printf "${GREEN} 5)${NC} no-users + headless + grep\n"
    printf "${GREEN} 6)${NC} no-users + headless + grep + trace\n\n"
    printf "${GREEN} 7)${NC} with-users + headed\n"
    printf "${GREEN} 8)${NC} with-users + headed + trace\n"
    printf "${GREEN} 9)${NC} with-users + headless\n"
    printf "${GREEN}10)${NC} with-users + headless + trace\n"
    printf "${GREEN}11)${NC} with-users + headless + grep\n"
    printf "${GREEN}12)${NC} with-users + headless + grep + trace\n\n"

    read -e -r -p "❯ Select option: " FLOW

    case "$FLOW" in
      1|2|3|4|5|6|7|8|9|10|11|12)
        return 0
        ;;
      *)
        warn "Invalid option."
        ;;
    esac
  done
}

is_with_users_flow() {
  [[ "$FLOW" =~ ^(7|8|9|10|11|12)$ ]]
}

is_grep_flow() {
  [[ "$FLOW" =~ ^(5|6|11|12)$ ]]
}

get_saved_nova() {
  if [[ -f "$LAST_NOVA_FILE" ]]; then
    cat "$LAST_NOVA_FILE"
  fi
}

save_nova() {
  printf '%s\n' "$1" > "$LAST_NOVA_FILE"
}

prompt_new_nova() {
  local input=''

  while true; do
    read -e -r -p "Enter NOVA number (example: 264): " input

    if [[ "$input" =~ ^[0-9]+$ ]]; then
      NOVA="nova-${input}"
      save_nova "$input"
      return 0
    fi

    warn "Invalid NOVA number."
  done
}

prompt_nova() {
  local saved_nova=''
  local confirm=''

  saved_nova="$(get_saved_nova || true)"

  if [[ -n "$saved_nova" ]]; then
    while true; do
      read -e -r -p "The current saved NOVA is: ${saved_nova}. Do you want to use it? (y/n): " confirm

      case "$confirm" in
        y|Y)
          NOVA="nova-${saved_nova}"
          return 0
          ;;
        n|N)
          prompt_new_nova
          return 0
          ;;
        *)
          warn "Please enter y or n."
          ;;
      esac
    done
  fi

  prompt_new_nova
}

get_saved_spec() {
  if [[ -f "$LAST_SPEC_FILE" ]]; then
    cat "$LAST_SPEC_FILE"
  fi
}

save_spec() {
  printf '%s\n' "$1" > "$LAST_SPEC_FILE"
}

normalize_spec_name() {
  local input="$1"
  input="${input%.spec.ts}"
  input="${input%.ts}"
  printf '%s\n' "$input"
}

find_matching_specs() {
  local keyword="$1"

  if [[ ! -d "$SPEC_ROOT" ]]; then
    error "Spec root folder was not found: $SPEC_ROOT"
    return 1
  fi

  find "$SPEC_ROOT" -type f -name "*.spec.ts" | sort | while IFS= read -r file; do
    local rel
    local rel_lower
    local keyword_lower

    rel="${file#"$SPEC_ROOT"/}"
    rel_lower="$(printf '%s' "$rel" | tr '[:upper:]' '[:lower:]')"
    keyword_lower="$(printf '%s' "$keyword" | tr '[:upper:]' '[:lower:]')"

    if [[ -z "$keyword" || "$rel_lower" == *"$keyword_lower"* ]]; then
      printf '%s\n' "$rel"
    fi
  done
}

select_spec_with_fzf() {
  local keyword="$1"
  local selection=''

  selection="$(
    find_matching_specs "$keyword" | fzf \
      --height 60% \
      --layout=reverse \
      --border \
      --prompt="Select spec > " \
      --header="↑↓ move · enter select · esc cancel" \
      --color=fg:#c5c8c6,bg:#1d1f21,hl:#81a2be \
      --color=fg+:#ffffff,bg+:#282a2e,hl+:#5f819d \
      --color=info:#b294bb,prompt:#8abeb7,pointer:#ff66cc
  )" || return 1

  [[ -n "$selection" ]] || return 1

  SPEC="$(basename "$selection")"
  save_spec "$(normalize_spec_name "$SPEC")"

  local label="✦ Selected Spec "
  local full="${label}${SPEC}"

  local underline
  underline="$(printf '%*s' "${#full}" '' | tr ' ' '─')"

  printf "\n${PINK}%s${NC}\n" "$underline"
  printf "${PINK}%s${NC}${WHITE}%s${NC}\n" "$label" "$SPEC"
  printf "${PINK}%s${NC}\n\n" "$underline"

  return 0
}

prompt_new_spec_manual() {
  local input=''

  while true; do
    read -e -r -p "Enter spec name (without .spec.ts): " input

    if [[ -n "$input" ]]; then
      input="$(normalize_spec_name "$input")"
      SPEC="${input}.spec.ts"
      save_spec "$input"
      return 0
    fi

    warn "Spec name cannot be empty."
  done
}

prompt_new_spec_search() {
  local keyword=''
  local matches=''

  if ! has_fzf; then
    warn "fzf is not installed. Falling back to manual spec input."
    prompt_new_spec_manual
    return 0
  fi

  while true; do
    read -e -r -p "Enter a keyword to search specs (example: album): " keyword

    matches="$(find_matching_specs "$keyword" || true)"

    if [[ -z "$matches" ]]; then
      warn "No specs were found for: $keyword"
      read -e -r -p "Do you want to try again? (y/n): " retry

      case "$retry" in
        y|Y)
          continue
          ;;
        n|N)
          prompt_new_spec_manual
          return 0
          ;;
        *)
          warn "Please enter y or n."
          ;;
      esac
      continue
    fi

    printf "\n"
    print "Opening selector..."
    printf "\n"

    if select_spec_with_fzf "$keyword"; then
      return 0
    fi

    read -e -r -p "Selection cancelled. Do you want to search again? (y/n): " retry_after_cancel
    case "$retry_after_cancel" in
      y|Y)
        continue
        ;;
      n|N)
        prompt_new_spec_manual
        return 0
        ;;
      *)
        warn "Please enter y or n."
        ;;
    esac
  done
}

prompt_new_spec() {
  local mode=''

  while true; do
    printf "\n${CYAN_BOLD}SPEC SELECTION${NC}\n"
    printf "${GREEN}1)${NC} Search spec by keyword\n"
    printf "${GREEN}2)${NC} Enter spec manually\n\n"

    read -e -r -p "❯ Select option: " mode

    case "$mode" in
      1)
        prompt_new_spec_search
        return 0
        ;;
      2)
        prompt_new_spec_manual
        return 0
        ;;
      *)
        warn "Invalid option."
        ;;
    esac
  done
}

prompt_spec() {
  local saved_spec=''
  local confirm=''

  saved_spec="$(get_saved_spec || true)"

  if [[ -n "$saved_spec" ]]; then
    while true; do
      read -e -r -p "The current saved spec is: ${saved_spec}. Do you want to use it? (y/n): " confirm

      case "$confirm" in
        y|Y)
          SPEC="${saved_spec}.spec.ts"
          return 0
          ;;
        n|N)
          prompt_new_spec
          return 0
          ;;
        *)
          warn "Please enter y or n."
          ;;
      esac
    done
  fi

  prompt_new_spec
}

get_saved_user() {
  if [[ -f "$LAST_USER_FILE" ]]; then
    cat "$LAST_USER_FILE"
  fi
}

save_user() {
  printf '%s\n' "$1" > "$LAST_USER_FILE"
}

prompt_new_user() {
  local input=''

  while true; do
    read -e -r -p "Enter user/profile argument: " input

    if [[ -n "$input" ]]; then
      USER_ARG="$input"
      save_user "$input"
      return 0
    fi

    warn "User/profile argument cannot be empty."
  done
}

prompt_user() {
  local saved_user=''
  local confirm=''

  saved_user="$(get_saved_user || true)"

  if [[ -n "$saved_user" ]]; then
    while true; do
      read -e -r -p "The current saved user/profile is: ${saved_user}. Do you want to use it? (y/n): " confirm

      case "$confirm" in
        y|Y)
          USER_ARG="$saved_user"
          return 0
          ;;
        n|N)
          prompt_new_user
          return 0
          ;;
        *)
          warn "Please enter y or n."
          ;;
      esac
    done
  fi

  prompt_new_user
}

get_saved_grep() {
  if [[ -f "$LAST_GREP_FILE" ]]; then
    cat "$LAST_GREP_FILE"
  fi
}

save_grep() {
  printf '%s\n' "$1" > "$LAST_GREP_FILE"
}

prompt_new_grep() {
  local input=''

  while true; do
    printf "\n${CYAN_BOLD}GREP PATTERN${NC}\n"
    printf "${GRAY}Examples: @smoke   @longRunning   plans   login${NC}\n\n"

    read -e -r -p "Enter grep pattern: " input

    if [[ -n "$input" ]]; then
      GREP_PATTERN="$input"
      save_grep "$input"
      return 0
    fi

    warn "Grep pattern cannot be empty."
  done
}

prompt_grep() {
  local saved_grep=''
  local confirm=''

  saved_grep="$(get_saved_grep || true)"

  if [[ -n "$saved_grep" ]]; then
    while true; do
      read -e -r -p "The current saved grep pattern is: ${saved_grep}. Do you want to use it? (y/n): " confirm

      case "$confirm" in
        y|Y)
          GREP_PATTERN="$saved_grep"
          return 0
          ;;
        n|N)
          prompt_new_grep
          return 0
          ;;
        *)
          warn "Please enter y or n."
          ;;
      esac
    done
  fi

  prompt_new_grep
}

build_command() {
  local base=''
  local flags=''

  if is_with_users_flow; then
    base="npm run test:with-users"
  else
    base="npm run test:no-users"
  fi

  case "$FLOW" in
    1|7)  flags="--headed" ;;
    2|8)  flags="--headed --trace on" ;;
    3|9)  flags="" ;;
    4|10) flags="--trace on" ;;
    5|11) flags="--grep \"${GREP_PATTERN}\"" ;;
    6|12) flags="--grep \"${GREP_PATTERN}\" --trace on" ;;
  esac

  if is_grep_flow; then
    if is_with_users_flow; then
      COMMAND="${base} -- ${NOVA} ${USER_ARG} ${flags}"
    else
      COMMAND="${base} -- ${NOVA} ${flags}"
    fi
    return 0
  fi

  if is_with_users_flow; then
    if [[ -n "$flags" ]]; then
      COMMAND="${base} -- ${NOVA} ${USER_ARG} ${SPEC} ${flags}"
      return 0
    fi
    COMMAND="${base} -- ${NOVA} ${USER_ARG} ${SPEC}"
    return 0
  fi

  if [[ -n "$flags" ]]; then
    COMMAND="${base} -- ${NOVA} ${SPEC} ${flags}"
    return 0
  fi

  COMMAND="${base} -- ${NOVA} ${SPEC}"
}

run() {
  print "Running command:"
  printf "%s\n\n" "$COMMAND"
  eval "$COMMAND"
  ok "Done."
}

main() {
  local confirm=''

  prompt_flow
  prompt_nova

  if is_with_users_flow; then
    prompt_user
  fi

  if is_grep_flow; then
    prompt_grep
  else
    prompt_spec
  fi

  build_command

  printf "\n"
  printf "${CYAN_BOLD}SUMMARY${NC}\n"
  printf "${CYAN}Option:${NC} ${WHITE}%s${NC}\n" "$FLOW"
  printf "${CYAN}NOVA:${NC} ${WHITE}%s${NC}\n" "$NOVA"

  if is_with_users_flow; then
    printf "${CYAN}User/Profile:${NC} ${WHITE}%s${NC}\n" "$USER_ARG"
  fi

  if is_grep_flow; then
    printf "${CYAN}Grep:${NC} ${WHITE}%s${NC}\n" "$GREP_PATTERN"
  else
    printf "${CYAN}Spec:${NC} ${WHITE}%s${NC}\n" "$SPEC"
  fi

  printf "${GRAY}Command:${NC} ${WHITE}%s${NC}\n\n" "$COMMAND"

  read -e -r -p "Run this command? (y/n): " confirm
  [[ "$confirm" =~ ^[Yy]$ ]] || exit 0

  run
}

main "$@"
