#!/usr/bin/env bash

CYAN='\033[0;36m'
CYAN_BOLD='\033[1;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
WHITE='\033[1;37m'
GRAY='\033[0;90m'
PINK='\033[38;5;213m'
NC='\033[0m'

SEARCH_ROOT="${1:-$HOME}"
LAST_DIR_FILE="$HOME/.qa-last-dir"
SELECTED_DIR=''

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

get_saved_dir() {
  if [[ -f "$LAST_DIR_FILE" ]]; then
    cat "$LAST_DIR_FILE"
  fi
}

save_dir() {
  printf '%s\n' "$1" > "$LAST_DIR_FILE"
}

find_matching_dirs() {
  local keyword="$1"

  if [[ ! -d "$SEARCH_ROOT" ]]; then
    error "Search root folder was not found: $SEARCH_ROOT"
    return 1
  fi

  find "$SEARCH_ROOT" -type d 2>/dev/null | sort | while IFS= read -r dir; do
    local dir_lower
    local keyword_lower

    dir_lower="$(printf '%s' "$dir" | tr '[:upper:]' '[:lower:]')"
    keyword_lower="$(printf '%s' "$keyword" | tr '[:upper:]' '[:lower:]')"

    if [[ -z "$keyword" || "$dir_lower" == *"$keyword_lower"* ]]; then
      printf '%s\n' "$dir"
    fi
  done
}

select_dir_with_fzf() {
  local keyword="$1"
  local selection=''

  selection="$(
    find_matching_dirs "$keyword" | fzf \
      --height 60% \
      --layout=reverse \
      --border \
      --prompt="Select folder > " \
      --header="↑↓ move • enter select • esc cancel" \
      --color=fg:#c5c8c6,bg:#1d1f21,hl:#81a2be \
      --color=fg+:#ffffff,bg+:#282a2e,hl+:#5f819d \
      --color=info:#b294bb,prompt:#8abeb7,pointer:#ff66cc
  )" || return 1

  [[ -n "$selection" ]] || return 1

  SELECTED_DIR="$selection"
  save_dir "$selection"

  local label="✔ Selected Folder "
  local full="${label}${SELECTED_DIR}"
  local underline

  underline="$(printf '%*s' "${#full}" '' | tr ' ' '━')"

  printf "\n${PINK}%s${NC}\n" "$underline"
  printf "${PINK}%s${NC}${WHITE}%s${NC}\n" "$label" "$SELECTED_DIR"
  printf "${PINK}%s${NC}\n\n" "$underline"

  return 0
}

prompt_new_dir() {
  local keyword=''
  local retry=''

  if ! has_fzf; then
    error "fzf is not installed."
    return 1
  fi

  while true; do
    read -e -r -p "Enter a keyword to search folders: " keyword

    if [[ -z "$(find_matching_dirs "$keyword" || true)" ]]; then
      warn "No folders were found for: $keyword"
      read -e -r -p "Do you want to try again? (y/n): " retry

      case "$retry" in
        y|Y)
          continue
          ;;
        *)
          return 1
          ;;
      esac
    fi

    printf "\n"
    print "Opening selector..."
    printf "\n"

    if select_dir_with_fzf "$keyword"; then
      return 0
    fi

    read -e -r -p "Selection cancelled. Do you want to search again? (y/n): " retry
    case "$retry" in
      y|Y)
        continue
        ;;
      *)
        return 1
        ;;
    esac
  done
}

prompt_dir() {
  local saved_dir=''
  local confirm=''

  saved_dir="$(get_saved_dir || true)"

  if [[ -n "$saved_dir" && -d "$saved_dir" ]]; then
    while true; do
      read -e -r -p "The current saved folder is: ${saved_dir}. Do you want to use it? (y/n): " confirm

      case "$confirm" in
        y|Y)
          SELECTED_DIR="$saved_dir"
          return 0
          ;;
        n|N)
          prompt_new_dir
          return $?
          ;;
        *)
          warn "Please enter y or n."
          ;;
      esac
    done
  fi

  prompt_new_dir
}

main() {
  prompt_dir || return 1

  printf "\n${CYAN_BOLD}SUMMARY${NC}\n"
  printf "${CYAN}Search root:${NC} ${WHITE}%s${NC}\n" "$SEARCH_ROOT"
  printf "${CYAN}Folder:${NC} ${WHITE}%s${NC}\n\n" "$SELECTED_DIR"

  cd "$SELECTED_DIR" || return 1
  ok "Moved to: $SELECTED_DIR"
}