#!/usr/bin/env bash
# install.sh — install the howls skills for claude / codex / agy from ONE real copy plus relative symlinks.
# Owns only what its manifest lists (~/.howl/install/manifest.tsv or <project>/.howl/install/manifest.tsv).
# Runs on macOS bash 3.2 and Linux; jq only for JSON merges (skills.json, .skill-lock.json).
set -u
umask 022

usage() { cat <<'EOF'
Usage: bash install.sh [flags]            (no flags on a terminal: asks main / workers / scope)
  --main claude|codex|agy   provider whose root holds the real copy (default: agy, else codex, else claude)
  --workers a,b|none        other providers to serve (default: every other installed provider)
  --scope user|project      user: ~/.claude/skills + ~/.agents/skills; project: <project>/.claude|.agents/skills
  --project DIR             project root for --scope project (default: git top level of cwd)
  --repos LIST              default pm,ba,dev,tester,devops,orca,lib; also herdr (deprecated), teacher
                            (lib = howls-lib, script dùng chung; tự thêm khi chọn pm|dev|tester|devops)
Personal settings (never in this repo): ${XDG_CONFIG_HOME:-~/.config}/howls/install.conf, KEY=VALUE lines:
  backup_remote=<base URL>  extra remote tried after GitHub: <base>/howls-<repo>.git
  extra_repos=a,b           extra repos (howls-<name>) added to the default set when --repos is not given
  --from DIR                use the howls-* working trees in DIR (no network; --ref ignored)
  --ref latest|main|TAG     ref to export (default latest = newest tag)
  --copy                    real copies in both roots, no symlinks
  --adopt                   take over same-named dirs installed by `npx skills` (moved to a backup dir)
  --replace-plugins         uninstall duplicate howls Claude plugins first
  --playwright              install ~/.howl/bin/playwright-mcp.sh and register it for codex / agy (user scope)
  --dry-run  --status  --uninstall  --self-check  -y
EOF
}
say() { printf '%s\n' "$*"; }
warn() { printf 'warn: %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }
words() { printf '%s' "$1" | tr , ' '; }
has() { case ",$1," in *",$2,"*) return 0 ;; esac; return 1; }
tty_ok() { { : </dev/tty; } 2>/dev/null; }
ask() { local a; printf '%s [%s]: ' "$1" "$2" >/dev/tty; read -r a </dev/tty || a=; printf '%s' "${a:-$2}"; }

MAIN= WORKERS=- SCOPE=user PROJECT= REPOS=pm,ba,dev,tester,devops,orca,lib FROM= REF=latest REPOS_SET=0
# personal settings live outside the repo; parsed as data, never sourced
CONF=${XDG_CONFIG_HOME:-$HOME/.config}/howls/install.conf BACKUP= EXTRA=
if [ -f "$CONF" ]; then
  while IFS='=' read -r k v; do
    case $k in backup_remote) BACKUP=${v%/} ;; extra_repos) EXTRA=$v ;; esac
  done < <(grep -E '^(backup_remote|extra_repos)=' "$CONF")
fi
COPY=0 ADOPT=0 REPLACE=0 PW=0 DRY=0 YES=0 MODE=install NARGS=$#
SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
while [ $# -gt 0 ]; do
  case $1 in
    --main) MAIN=${2:-}; shift ;;
    --workers) WORKERS=${2:-}; shift ;;
    --scope) SCOPE=${2:-}; shift ;;
    --project) PROJECT=${2:-}; shift ;;
    --repos) REPOS=${2:-}; REPOS_SET=1; shift ;;
    --from) FROM=${2:-}; shift ;;
    --ref) REF=${2:-}; shift ;;
    --copy) COPY=1 ;; --adopt) ADOPT=1 ;; --replace-plugins) REPLACE=1 ;; --playwright) PW=1 ;;
    --dry-run) DRY=1 ;; --status) MODE=status ;; --uninstall) MODE=uninstall ;; --self-check) MODE=selfcheck ;;
    -y | --yes) YES=1 ;;
    -h | --help) usage; exit 0 ;;
    *) die "unknown flag: $1 (see --help)" ;;
  esac
  shift
done
[ $REPOS_SET = 0 ] && [ -n "$EXTRA" ] && REPOS=$REPOS,$EXTRA
# script của pm|dev|tester|devops gọi ../howls-lib/scripts — cài kèm
case ",$REPOS," in *,lib,*) ;; *,pm,* | *,dev,* | *,tester,* | *,devops,*) REPOS=$REPOS,lib ;; esac

# --- providers: never trust shell aliases / functions; call CLIs by absolute path ---------------------------------
unset -f claude codex agy npx 2>/dev/null || true
find_cli() {
  local d; type -P "$1" 2>/dev/null && return
  for d in "$HOME/.local/bin" /opt/homebrew/bin /usr/local/bin; do [ -x "$d/$1" ] && { echo "$d/$1"; return; }; done
  return 0
}
CLAUDE_BIN=$(find_cli claude) CODEX_BIN=$(find_cli codex) AGY_BIN=$(find_cli agy)
bin() { case $1 in claude) echo "$CLAUDE_BIN" ;; codex) echo "$CODEX_BIN" ;; agy) echo "$AGY_BIN" ;; esac; }
INSTALLED=; for p in agy codex claude; do [ -n "$(bin $p)" ] && INSTALLED="$INSTALLED,$p"; done; INSTALLED=${INSTALLED#,}
default_main() { local p; for p in agy codex claude; do has "$INSTALLED" $p && { echo $p; return; }; done; echo claude; }
default_workers() { local p w=; for p in $(words "$INSTALLED"); do [ "$p" = "$1" ] || w="$w,$p"; done; echo "${w#,}"; }

if [ "$NARGS" -eq 0 ] && tty_ok; then
  MAIN=$(ask "main provider (claude|codex|agy)" "$(default_main)")
  WORKERS=$(ask "workers (comma list or none)" "$(w=$(default_workers "$MAIN"); echo "${w:-none}")")
  SCOPE=$(ask "scope (user|project)" user)
fi

# --- paths ------------------------------------------------------------------------------------------------------
A=.agents/skills C=.claude/skills   # relative to BASE; codex + agy share A, claude reads C
LOCK=$HOME/.agents/.skill-lock.json PLUGINS=$HOME/.claude/plugins/installed_plugins.json
AGYJSON=$HOME/.gemini/config/skills.json AGYWANT=$HOME/.agents/skills
resolve_base() {
  case $SCOPE in
    user) BASE=$HOME ;;
    project)
      [ -n "$PROJECT" ] || PROJECT=$(git rev-parse --show-toplevel 2>/dev/null) || die "--scope project: not in a git repo, pass --project DIR"
      PROJECT=$(cd "$PROJECT" 2>/dev/null && pwd) || die "no such directory: $PROJECT"
      # ponytail: a .git FILE means linked worktree (or submodule); compare git-common-dir if submodules matter
      [ -f "$PROJECT/.git" ] && die "$PROJECT is a linked git worktree; run in the main checkout: $(git -C "$PROJECT" worktree list | awk 'NR==1{print $1}')"
      BASE=$PROJECT ;;
    *) die "--scope must be user or project" ;;
  esac
  MAN=$BASE/.howl/install/manifest.tsv
}
# A project manifest and the dirs around it may come from a clone: never write or delete through them blindly.
safe_roots() { # project scope: no symlink anywhere on the way to a skill root (user scope trusts its own home)
  local d; [ "$SCOPE" = project ] || return 0
  for d in "${A%/*}" "$A" "${C%/*}" "$C"; do
    [ -L "$BASE/$d" ] && die "$BASE/$d is a symlink; refusing to write or delete through it"
  done
  return 0
}
man_ok() { # kind path extra → 0 only for a record install.sh itself could have written in this scope
  case $1:$2 in
    dir:"$A"/* | dir:"$C"/* | link:"$A"/* | link:"$C"/*) case ${2#*/skills/} in '' | *[!a-z0-9-]*) return 1 ;; esac ;;
    wrapper:.howl/bin/playwright-mcp.sh | agyjson:.gemini/config/skills.json) [ "$SCOPE" = user ] ;;
    mcp:mcp:codex | mcp:mcp:agy) [ "$SCOPE" = user ] && [ "$3" = playwright ] ;;
    *) return 1 ;;
  esac
}

# --- manifest: "kind<TAB>path-relative-to-BASE<TAB>extra", sorted, no timestamps ---------------------------------
owned() { [ -f "$MAN" ] && awk -F'\t' -v p="$1" '$2==p{f=1} END{exit !f}' "$MAN"; }
man_get() { [ -f "$MAN" ] && awk -F'\t' -v k="$1" -v p="$2" '$1==k && $2==p{print $3}' "$MAN"; }
rec() { printf '%s\t%s\t%s\n' "$1" "$2" "${3:-}" >>"$NEWMAN"; }
N_NEW=0 N_UPD=0 N_SAME=0 N_SKIP=0 NPX=
note() {
  printf '  %-8s %s\n' "$1" "$2"
  case $1 in new) N_NEW=$((N_NEW + 1)) ;; update) N_UPD=$((N_UPD + 1)) ;; same) N_SAME=$((N_SAME + 1)) ;; skip) N_SKIP=$((N_SKIP + 1)) ;; esac
}
tree_hash() { # names + contents of every file / link under $1
  (cd "$1" && find . \( -type f -o -type l \) -print | LC_ALL=C sort | while IFS= read -r f; do
    printf '%s\n' "$f"; if [ -L "$f" ]; then readlink "$f"; else cksum <"$f"; fi
  done) | cksum | awk '{print $1}'
}
fm_name() { awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit}
  NR>1 && /^name:/ {sub(/^name:[ \t]*/,""); gsub(/["\047]/,""); sub(/[ \t\r]+$/,""); print; exit}' "$1"; }
plugin_dups() { # howls Claude plugins that would duplicate the selected repos
  [ -f "$PLUGINS" ] || return 0
  local r l; l=$(words "$REPOS"); [ "$REPOS" = teacher ] || l="team $l"
  for r in $l; do grep -q "\"howls-$r@howls-skills\"" "$PLUGINS" && echo "howls-$r@howls-skills"; done; return 0
}

# --- sources ----------------------------------------------------------------------------------------------------
export GIT_TERMINAL_PROMPT=0
: "${GIT_SSH_COMMAND:=ssh -o BatchMode=yes}"; export GIT_SSH_COMMAND
CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/howls-skills
remotes() {
  if [ -n "${HOWLS_REMOTE_BASE:-}" ]; then echo "$HOWLS_REMOTE_BASE/howls-$1.git"; return; fi
  echo "git@github.com:howls-skills/howls-$1.git"
  echo "https://github.com/howls-skills/howls-$1.git"
  [ -z "$BACKUP" ] || echo "$BACKUP/howls-$1.git"
}
fetch() { # repo → SRC (directory holding the repo files at the chosen ref)
  local r=$1 c=$CACHE/howls-$1.git u ok=0 ref
  if [ -n "$FROM" ]; then SRC=$FROM/howls-$r; [ -d "$SRC" ] || die "--from: $SRC not found"; return; fi
  mkdir -p "$CACHE"
  # ponytail: --dry-run still refreshes this download cache (installed files stay untouched)
  for u in $(remotes "$r"); do
    if [ -d "$c" ]; then git -C "$c" fetch -q --force --prune --tags --update-head-ok "$u" '+refs/heads/*:refs/heads/*' 2>/dev/null
    else git clone -q --bare "$u" "$c" 2>/dev/null; fi && { ok=1; break; }
  done
  [ $ok = 1 ] || die "howls-$r: every remote failed — private repo: add an SSH key or run \`gh auth setup-git\`"
  [ -n "$BACKUP" ] && case $u in "$BACKUP"/*) warn "howls-$r: fetched from backup_remote (may be stale)" ;; esac
  case $REF in latest) ref=$(git -C "$c" tag --sort=-v:refname | head -1); [ -n "$ref" ] || ref=HEAD ;; *) ref=$REF ;; esac
  git -C "$c" rev-parse -q --verify "$ref^{commit}" >/dev/null || die "howls-$r: no ref $ref"
  SRC=$STAGE/src/$r; mkdir -p "$SRC"; git -C "$c" archive "$ref" | tar -x -C "$SRC" || die "howls-$r: export of $ref failed"
  say "  source   howls-$r @ $ref"
}
collect() { # SRC repo → $STAGE/skills/<name>, NAMES
  local s d n
  if [ -d "$SRC/skills" ]; then
    for s in "$SRC"/skills/*/SKILL.md; do
      [ -f "$s" ] || continue; d=${s%/SKILL.md}; n=${d##*/}
      [ "$(fm_name "$s")" = "$n" ] || die "howls-$2: skills/$n/SKILL.md frontmatter name is '$(fm_name "$s")', not '$n'"
      add_skill "$n" && cp -R "$d" "$STAGE/skills/$n"
    done
  elif [ -f "$SRC/SKILL.md" ]; then
    n=$(fm_name "$SRC/SKILL.md"); add_skill "$n" && mkdir "$STAGE/skills/$n"
    for d in SKILL.md references assets scripts templates; do [ -e "$SRC/$d" ] && cp -R "$SRC/$d" "$STAGE/skills/$n/"; done
  else die "howls-$2: no skills/ and no SKILL.md"; fi
}
add_skill() {
  case $1 in '' | *[!a-z0-9-]*) die "unsafe skill name '$1'" ;; esac
  [ -e "$STAGE/skills/$1" ] && die "skill $1 comes from two repos"
  mkdir -p "$STAGE/skills"; NAMES="$NAMES $1"
}

# --- placing ----------------------------------------------------------------------------------------------------
swap_in() { # staged dest: move old aside, move new in, drop old; restore on failure
  local old=$STAGE/old; rm -rf "$old"; mkdir -p "$(dirname "$2")"
  if [ -e "$2" ] || [ -L "$2" ]; then mv "$2" "$old" || die "cannot move $2 aside"; fi
  if ! mv "$1" "$2"; then { [ -e "$old" ] || [ -L "$old" ]; } && mv "$old" "$2"; die "cannot install $2"; fi
  rm -rf "$old"
}
claim() { # name rel → 0 when we may write BASE/rel
  local n=$1 t=$BASE/$2 r real
  owned "$2" && return 0
  [ -e "$t" ] || [ -L "$t" ] || return 0
  if [ -L "$t" ]; then # a link already pointing at one of our roots → adopt
    real=$(cd "$t" 2>/dev/null && pwd -P) || real=
    for r in "$A" "$C"; do
      [ -n "$real" ] && [ "$BASE/$r/$n" != "$t" ] && [ "$real" = "$(cd "$BASE/$r/$n" 2>/dev/null && pwd -P)" ] && { note adopt "$2"; return 0; }
    done
  elif [ "$SCOPE" = user ] && [ -f "$LOCK" ] && grep -q "\"$n\"[[:space:]]*:" "$LOCK"; then
    [ $ADOPT = 1 ] || { NPX="$NPX $n"; note skip "$2 (installed by npx skills)"; return 1; }
    note adopt "$2 (npx skills dir → .howl/install/backup/$n)"
    [ $DRY = 1 ] && return 0
    mkdir -p "$BASE/.howl/install/backup"; rm -rf "$BASE/.howl/install/backup/$n"; mv "$t" "$BASE/.howl/install/backup/$n"
    if command -v jq >/dev/null; then jq --arg k "$n" 'del(.skills[$k])' "$LOCK" >"$LOCK.tmp" && mv "$LOCK.tmp" "$LOCK"
    else warn "no jq: remove \"$n\" from $LOCK by hand"; fi
    return 0
  fi
  note skip "$2 (exists, not ours)"; return 1
}
place_dir() { # name root
  local rel=$2/$1 t=$BASE/$2/$1 h; h=$(tree_hash "$STAGE/skills/$1")
  claim "$1" "$rel" || return 1
  if [ -d "$t" ] && [ ! -L "$t" ] && [ "$(tree_hash "$t")" = "$h" ]; then note same "$rel"
  else
    if [ -e "$t" ] || [ -L "$t" ]; then note update "$rel"; else note new "$rel"; fi
    [ $DRY = 1 ] || { cp -R "$STAGE/skills/$1" "$STAGE/put" && swap_in "$STAGE/put" "$t"; }
  fi
  rec dir "$rel" "$h"
}
place_link() { # name root target
  local rel=$2/$1 t=$BASE/$2/$1
  claim "$1" "$rel" || return 1
  if [ -L "$t" ] && [ "$(readlink "$t")" = "$3" ]; then note same "$rel"
  else
    if [ -e "$t" ] || [ -L "$t" ]; then note update "$rel"; else note new "$rel"; fi
    [ $DRY = 1 ] || { rm -f "$STAGE/put"; ln -s "$3" "$STAGE/put" && swap_in "$STAGE/put" "$t"; }
  fi
  rec link "$rel" "$3"
}
agy_json() { # agy (user scope) reads the dirs listed in ~/.gemini/config/skills.json
  local rel=${AGYJSON#"$HOME"/} present=1
  if [ -f "$AGYJSON" ]; then
    if command -v jq >/dev/null; then jq -e --arg p "$AGYWANT" 'any(.entries[]?; .path==$p)' "$AGYJSON" >/dev/null || present=0
    else grep -q "\"$AGYWANT\"" "$AGYJSON" || present=0; fi
    if [ $present = 1 ]; then note same "$rel entry"; return; fi
    command -v jq >/dev/null || { warn "no jq: add {\"path\":\"$AGYWANT\"} to \"entries\" in $AGYJSON"; return; }
    note update "$rel entry"
    [ $DRY = 1 ] || { jq -c --arg p "$AGYWANT" '.entries = ((.entries // []) + [{path: $p}])' "$AGYJSON" >"$AGYJSON.tmp" && mv "$AGYJSON.tmp" "$AGYJSON"; }
  else
    note new "$rel"
    [ $DRY = 1 ] || { mkdir -p "$(dirname "$AGYJSON")"; printf '{"entries":[{"path":"%s"}]}\n' "$AGYWANT" >"$AGYJSON"; }
  fi
  rec agyjson "$rel" "$AGYWANT"
}
playwright() {
  local src=$STAGE/skills/pm-init/templates/playwright-mcp.sh w=$HOME/.howl/bin/playwright-mcp.sh
  [ "$SCOPE" = user ] || { warn "--playwright works at user scope only"; return; }
  [ -f "$src" ] || { warn "--playwright needs pm-init (repo pm) in this run"; return; }
  if cmp -s "$src" "$w"; then note same .howl/bin/playwright-mcp.sh; else note new .howl/bin/playwright-mcp.sh; fi
  [ $DRY = 1 ] || { mkdir -p "$(dirname "$w")" && cp "$src" "$w" && chmod +x "$w"; }
  rec wrapper .howl/bin/playwright-mcp.sh
  if [ -n "$CODEX_BIN" ]; then
    if "$CODEX_BIN" mcp get playwright >/dev/null 2>&1; then note same "codex mcp playwright"
    else note new "codex mcp playwright"
      [ $DRY = 1 ] || "$CODEX_BIN" mcp add playwright -- bash "$w" >/dev/null || warn "codex mcp add failed"; rec mcp mcp:codex playwright
    fi
  fi
  if [ -n "$AGY_BIN" ]; then # `agy mcp add` is add-or-update: never re-run it, never take over a foreign entry
    if [ -n "$(man_get mcp mcp:agy)" ]; then note same "agy mcp playwright"
    elif "$AGY_BIN" mcp list 2>/dev/null | grep -qw playwright; then note skip "agy mcp playwright (exists, not ours)"
    else note new "agy mcp playwright"
      [ $DRY = 1 ] || "$AGY_BIN" mcp add playwright bash "$w" >/dev/null || warn "agy mcp add failed"; rec mcp mcp:agy playwright
    fi
  fi
}

# --- modes ------------------------------------------------------------------------------------------------------
status() {
  local k p x t s f g=
  say "manifest: $MAN"
  if [ -f "$MAN" ]; then
    while IFS=$'\t' read -r k p x; do
      t=$BASE/$p; s=$x
      case $k in
        dir) if [ -L "$t" ] || [ ! -d "$t" ]; then s=missing; elif [ "$(tree_hash "$t")" != "$x" ]; then s=modified; else s=ok; fi ;;
        link) if [ ! -L "$t" ]; then s=missing; elif [ ! -e "$t" ]; then s=dangling; elif [ "$(readlink "$t")" != "$x" ]; then s=modified; else s=ok; fi ;;
      esac
      printf '  %-9s %-8s %s\n' "$s" "$k" "$p"
    done <"$MAN"
  else say "  (nothing installed by install.sh here)"; fi
  for f in $(plugin_dups); do say "  duplicate Claude plugin: claude plugin uninstall $f"; done
  # ponytail: howls names guessed by role prefix; read the manifest names if other prefixes appear
  for f in "$HOME"/.gemini/config/skills/*; do case ${f##*/} in pm-* | ba-* | dev-* | tester-* | devops-*) g="$g ${f##*/}" ;; esac; done
  [ -z "$g" ] || say "  agy loads these twice (also in ~/.gemini/config/skills/):$g"
}
uninstall() {
  local k p x
  [ -f "$MAN" ] || { say "nothing to uninstall: no $MAN"; return; }
  safe_roots
  while IFS=$'\t' read -r k p x; do
    man_ok "$k" "$p" "$x" || { warn "ignored manifest line: $k $p"; continue; }
    note remove "$k $p"; [ $DRY = 1 ] && continue
    case $k in
      dir) [ -d "$BASE/$p" ] && [ ! -L "$BASE/$p" ] && rm -rf "${BASE:?}/$p" ;;
      link | wrapper) rm -f "${BASE:?}/$p" ;;
      agyjson) if command -v jq >/dev/null && [ -f "$BASE/$p" ]; then
          jq -c --arg p "$x" '.entries |= map(select(.path != $p))' "$BASE/$p" >"$BASE/$p.tmp" && mv "$BASE/$p.tmp" "$BASE/$p"
          [ "$(jq '.entries | length' "$BASE/$p")" = 0 ] && rm -f "$BASE/$p"
        else warn "remove {\"path\":\"$x\"} from $BASE/$p by hand"; fi ;;
      mcp) case $p in
          mcp:codex) [ -n "$CODEX_BIN" ] && "$CODEX_BIN" mcp remove "$x" >/dev/null ;;
          mcp:agy) [ -n "$AGY_BIN" ] && "$AGY_BIN" mcp remove "$x" >/dev/null ;; # ponytail: `agy mcp remove` unverified
        esac ;;
    esac
  done <"$MAN"
  [ $DRY = 1 ] || rm -f "$MAN"
}
install() {
  local p r n d needA=0 needC=0 dups SEL REAL= LINK=
  [ -n "$MAIN" ] || MAIN=$(default_main)
  [ "$WORKERS" = - ] && WORKERS=$(default_workers "$MAIN")
  [ "$WORKERS" = none ] && WORKERS=
  SEL=$MAIN${WORKERS:+,$WORKERS}
  for p in $(words "$SEL"); do
    case $p in claude | codex | agy) ;; *) die "unknown provider: $p" ;; esac
    [ -n "$(bin "$p")" ] || warn "$p is not installed; installing its skills anyway"
  done
  for r in $(words "$REPOS"); do
    case $r in
      pm | ba | dev | tester | devops | orca | lib) ;;
      herdr) warn "howls-herdr is deprecated — use orca (pm-orca)" ;;
      teacher) warn "howls-teacher: also run its own install.sh for the Python deps" ;;
      *) has "$EXTRA" "$r" || die "unknown repo: $r (personal repos go in extra_repos of $CONF)" ;;
    esac
  done
  [ -n "$FROM" ] && [ "$REF" != latest ] && warn "--from uses the working trees as they are; --ref ignored"
  has "$SEL" claude && needC=1
  { has "$SEL" codex || has "$SEL" agy; } && needA=1
  dups=; [ $needC = 1 ] && dups=$(plugin_dups)
  if [ -n "$dups" ] && [ $REPLACE = 0 ]; then
    warn "Claude plugins already provide these skills; skipping $C. Remove them (or re-run with --replace-plugins):"
    for d in $dups; do say "  claude plugin uninstall $d"; done
    needC=0
  fi
  if [ "$MAIN" = claude ] && [ $needC = 1 ]; then REAL=$C; [ $needA = 1 ] && LINK=$A
  elif [ $needA = 1 ]; then REAL=$A; [ $needC = 1 ] && LINK=$C; fi
  [ -n "$REAL" ] || die "nothing to install: no provider root left"
  safe_roots
  say "providers: claude=${CLAUDE_BIN:--} codex=${CODEX_BIN:--} agy=${AGY_BIN:--}"
  say "plan: main=$MAIN workers=${WORKERS:-none} scope=$SCOPE base=$BASE real=$REAL link=${LINK:--} copy=$COPY repos=$REPOS ref=$REF"
  if [ $YES = 0 ] && [ $DRY = 0 ] && tty_ok; then
    case $(ask "proceed? (y/n)" y) in y | Y | yes) ;; *) die "aborted" ;; esac
  fi
  if [ $DRY = 1 ]; then STAGE=$(mktemp -d "${TMPDIR:-/tmp}/howls-install.XXXXXX")
  else mkdir -p "$BASE/.howl/install" && STAGE=$(mktemp -d "$BASE/.howl/install/stage.XXXXXX"); fi || die "cannot create staging dir"
  trap 'rm -rf "$STAGE"' EXIT
  NEWMAN=$STAGE/manifest.new NAMES=; : >"$NEWMAN"
  for r in $(words "$REPOS"); do fetch "$r"; collect "$r"; done
  if [ -n "$dups" ] && [ $REPLACE = 1 ]; then
    [ -n "$CLAUDE_BIN" ] || die "--replace-plugins needs the claude CLI"
    for d in $dups; do note remove "claude plugin $d"; [ $DRY = 1 ] || "$CLAUDE_BIN" plugin uninstall "$d" || warn "uninstall $d failed"; done
  fi
  for n in $NAMES; do
    place_dir "$n" "$REAL" || continue
    [ -n "$LINK" ] || continue
    if [ $COPY = 1 ]; then place_dir "$n" "$LINK"; else place_link "$n" "$LINK" "../../$REAL/$n"; fi
  done
  [ "$SCOPE" = user ] && has "$SEL" agy && agy_json
  [ $PW = 1 ] && playwright
  if [ $DRY = 0 ]; then
    { cat "$NEWMAN"; [ -f "$MAN" ] && awk -F'\t' -v new="$NEWMAN" 'BEGIN{while ((getline l < new) > 0) {split(l, a, "\t"); s[a[2]] = 1}} !s[$2]' "$MAN"; } |
      LC_ALL=C sort -u >"$MAN.tmp" && mv "$MAN.tmp" "$MAN"
  fi
  [ -z "$NPX" ] || say "skipped dirs installed by npx skills; run: npx skills remove -g$NPX   (or re-run with --adopt)"
  say "summary: $N_NEW new, $N_UPD updated, $N_SAME unchanged, $N_SKIP skipped$([ $DRY = 1 ] && echo ' (dry-run: nothing written)')"
}

# --- self-check: temp HOME, fixture repos, stub CLIs -------------------------------------------------------------
self_check() {
  local T H P s1 m1 x
  T=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/howls-selfcheck.XXXXXX")" && pwd -P); trap "rm -rf '$T'" EXIT
  mkdir -p "$T/bin" "$T/remote"
  for x in claude codex agy; do
    printf '%s\n' '#!/bin/sh' 'p=${0##*/}; echo "$p $*" >>"$STUB_DIR/log"' 'case "$1 $2" in' \
      '"mcp add") touch "$STUB_DIR/$p.$3" ;;' '"mcp get") [ -e "$STUB_DIR/$p.$3" ] ;;' \
      '"mcp remove") rm -f "$STUB_DIR/$p.$3" ;;' '"mcp list") ls "$STUB_DIR" | sed -n "s/^$p\.//p" ;;' 'esac' >"$T/bin/$x"
    chmod +x "$T/bin/$x"
  done
  commit() { git -C "$1" add -A && git -C "$1" -c user.name=t -c user.email=t@t commit -qm "$2" && { [ -z "${3:-}" ] || git -C "$1" tag "$3"; }; }
  P=$T/remote/howls-pm.git; git init -q "$P"; mkdir -p "$P/skills/pm-init/templates" "$P/skills/pm-orchestrate"
  printf -- '---\nname: pm-orchestrate\n---\n' >"$P/skills/pm-orchestrate/SKILL.md"
  printf 'echo pw\n' >"$P/skills/pm-init/templates/playwright-mcp.sh"
  for x in 1.0.0 1.10.0 1.9.0 main; do
    printf -- '---\nname: pm-init\n---\nv=%s\n' "$x" >"$P/skills/pm-init/SKILL.md"
    if [ $x = main ]; then commit "$P" $x; else commit "$P" $x v$x; fi
  done
  P=$T/remote/howls-orca.git; git init -q "$P"; mkdir -p "$P/references"
  printf -- '---\nname: "pm-orca"\n---\n' >"$P/SKILL.md"; for x in references/r.md README.md CHANGELOG.md CLAUDE.md; do echo x >"$P/$x"; done
  commit "$P" init v1.0.0
  P=$T/remote/howls-lib.git; git init -q "$P"; mkdir -p "$P/scripts"
  printf -- '---\nname: howls-lib\n---\n' >"$P/SKILL.md"; echo x >"$P/scripts/s.sh"
  commit "$P" init v1.0.0
  fail() { say "self-check: FAIL: $*"; sed 's/^/  | /' "$T/out"; exit 1; }
  t() { local m=$1; shift; "$@" || fail "$m"; }
  run() { env HOME="$H" XDG_CACHE_HOME="$H/.cache" XDG_CONFIG_HOME="$H/.config" HOWLS_REMOTE_BASE="$T/remote" STUB_DIR="$T" PATH="$T/bin:$PATH" \
    bash "$SELF" -y --repos pm,orca "$@" </dev/null >"$T/out" 2>&1; }
  fresh() {
    H=$T/$1; mkdir -p "$H/.agents/skills/foreign" "$H/.agents/skills/pm-orchestrate" "$H/.gemini/config"
    echo foreign >"$H/.agents/skills/foreign/SKILL.md"; echo npx >"$H/.agents/skills/pm-orchestrate/SKILL.md"
    printf '{"version":3,"skills":{"pm-orchestrate":{"source":"x"}}}\n' >"$H/.agents/.skill-lock.json"
    printf '{"entries":[{"path":"/other"}]}\n' >"$H/.gemini/config/skills.json"
  }
  snap() { (cd "$H" && find . -path ./.cache -prune -o \( -type f -o -type l \) -print | LC_ALL=C sort | while IFS= read -r f; do
    if [ -L "$f" ]; then echo "$f -> $(readlink "$f")"; else echo "$f $(cksum <"$f")"; fi; done); }
  links() { find "$H/.agents/skills" "$H/.claude/skills" -type l 2>/dev/null; }
  dangling() { find "$H/.agents/skills" "$H/.claude/skills" -type l ! -exec test -e {} \; -print 2>/dev/null; }
  ours() { grep -c "\"$H/.agents/skills\"" "$H/.gemini/config/skills.json"; }

  fresh u; run --main agy --workers claude,codex || fail "user install exit $?"
  t "stubs detected" grep -q "agy=$T/bin/agy" "$T/out"
  t "real dir in A" test -d "$H/.agents/skills/pm-init" -a ! -L "$H/.agents/skills/pm-init"
  t "C entry is a relative link" test "$(readlink "$H/.claude/skills/pm-init")" = ../../.agents/skills/pm-init
  t "C link readable" test -r "$H/.claude/skills/pm-orca/SKILL.md"
  t "default ref is v1.10.0" grep -qx v=1.10.0 "$H/.agents/skills/pm-init/SKILL.md"
  t "root layout keeps SKILL.md + references" test -f "$H/.agents/skills/pm-orca/references/r.md"
  t "lib auto-added with pm" test -f "$H/.agents/skills/howls-lib/scripts/s.sh"
  for x in README.md CHANGELOG.md CLAUDE.md .git; do t "root layout drops $x" test ! -e "$H/.agents/skills/pm-orca/$x"; done
  t "npx-locked dir untouched" grep -qx npx "$H/.agents/skills/pm-orchestrate/SKILL.md"
  t "npx hint printed" grep -q "npx skills remove -g pm-orchestrate" "$T/out"
  t "skills.json gets our entry" test "$(ours)" = 1
  t "skills.json keeps foreign entry" grep -q '"/other"' "$H/.gemini/config/skills.json"
  s1=$(snap); m1=$(cat "$H/.howl/install/manifest.tsv")
  run --main agy --workers claude,codex || fail "re-run exit"
  t "re-run changes nothing" test "$(snap)" = "$s1"
  t "manifest byte-identical" test "$(cat "$H/.howl/install/manifest.tsv")" = "$m1"
  t "no duplicate skills.json entry" test "$(ours)" = 1
  run --main claude --dry-run || fail "dry-run exit"
  t "dry-run changes nothing" test "$(snap)" = "$s1"
  run --main claude --workers codex,agy || fail "--main claude exit"
  t "--main claude: real dir in C" test -d "$H/.claude/skills/pm-init" -a ! -L "$H/.claude/skills/pm-init"
  t "--main claude: A is a link" test "$(readlink "$H/.agents/skills/pm-init")" = ../../.claude/skills/pm-init
  t "--main claude: no dangling link" test -z "$(dangling)"
  run --main agy --workers claude --copy || fail "--copy exit"
  t "--copy leaves zero symlinks" test -z "$(links)"
  run --main agy --workers claude,codex --adopt || fail "--adopt exit"
  t "--adopt replaces npx dir" grep -q "name: pm-orchestrate" "$H/.agents/skills/pm-orchestrate/SKILL.md"
  t "--adopt drops lock key" test -z "$(grep pm-orchestrate "$H/.agents/.skill-lock.json")"
  run --main agy --workers claude,codex --playwright && run --main agy --workers claude,codex --playwright || fail "--playwright exit"
  t "wrapper installed" test -x "$H/.howl/bin/playwright-mcp.sh"
  t "one codex mcp add" test "$(grep -c '^codex mcp add playwright' "$T/log")" = 1
  t "one agy mcp add" test "$(grep -c '^agy mcp add playwright' "$T/log")" = 1
  t "claude mcp untouched" test -z "$(grep '^claude mcp' "$T/log")"
  run --uninstall || fail "uninstall exit"
  t "foreign skill survives" test -f "$H/.agents/skills/foreign/SKILL.md"
  t "foreign skills.json entry survives" grep -q '"/other"' "$H/.gemini/config/skills.json"
  t "our skills.json entry removed" test "$(ours)" = 0
  t "skills removed" test ! -e "$H/.agents/skills/pm-init" -a ! -L "$H/.claude/skills/pm-init"
  t "mcp removed" test ! -e "$T/codex.playwright" -a ! -e "$T/agy.playwright"
  t "manifest removed" test ! -e "$H/.howl/install/manifest.tsv"

  fresh plug; mkdir -p "$H/.claude/plugins"; printf '{"plugins":{"howls-pm@howls-skills":[]}}\n' >"$H/.claude/plugins/installed_plugins.json"
  run --main agy --workers claude || fail "plugin-dup exit"
  t "plugin dup: Claude root skipped" test ! -e "$H/.claude/skills/pm-init" -a ! -L "$H/.claude/skills/pm-init"
  t "plugin dup: uninstall hint" grep -q "claude plugin uninstall howls-pm@howls-skills" "$T/out"
  t "plugin dup: agents root installed" test -d "$H/.agents/skills/pm-init"

  fresh conf; P=$T/remote/howls-x.git; git init -q "$P"; printf -- '---\nname: x-skill\n---\n' >"$P/SKILL.md"; commit "$P" init v1.0.0
  mkdir -p "$H/.config/howls"; printf 'backup_remote=https://backup.invalid/org/\nextra_repos=x\n$(touch %s/pwned)=1\n' "$T" >"$H/.config/howls/install.conf"
  run --repos pm,x --main agy --workers none || fail "extra_repos exit"
  t "extra repo from install.conf installed" test -f "$H/.agents/skills/x-skill/SKILL.md"
  t "install.conf is data, not code" test ! -e "$T/pwned"
  run --repos pm,y --main agy --workers none && fail "repo outside extra_repos must be refused"
  t "unknown repo names install.conf" grep -q "extra_repos of" "$T/out"

  fresh proj; P=$T/proj; git init -q "$P"; echo x >"$P/f"; commit "$P" init
  run --scope project --project "$P" --main agy --workers claude || fail "project exit"
  commit "$P" skills; git clone -q "$P" "$T/clone"
  t "project links resolve after clone" test -r "$T/clone/.claude/skills/pm-init/SKILL.md"
  printf 'dir\t.git\t\nlink\tf\t\nmcp\tmcp:codex\tplaywright\n' >>"$P/.howl/install/manifest.tsv"
  run --scope project --project "$P" --uninstall || fail "project uninstall exit"
  t "forged manifest lines ignored" test -d "$P/.git" -a -f "$P/f" -a "$(grep -c '^codex mcp remove' "$T/log")" = 1
  t "project uninstall removes its skills" test ! -e "$P/.agents/skills/pm-init" -a ! -L "$P/.claude/skills/pm-init"
  mkdir "$T/outside" "$T/evil"; ln -s "$T/outside" "$T/evil/.agents"
  run --scope project --project "$T/evil" --main agy --workers none && fail "skill root outside the project must be refused"
  t "nothing written outside the project" test -z "$(ls -A "$T/outside")"
  mkdir -p "$T/alias/.agents" "$T/alias/src" "$T/alias/.howl/install"; ln -s .. "$T/alias/.agents/skills"; echo x >"$T/alias/src/keep"
  printf 'dir\t.agents/skills/src\t\n' >"$T/alias/.howl/install/manifest.tsv"
  run --scope project --project "$T/alias" --uninstall && fail "skill root that is a symlink must be refused"
  t "in-project symlink alias deletes nothing" test -f "$T/alias/src/keep"
  git -C "$P" worktree add -q "$T/wt" 2>/dev/null
  run --scope project --project "$T/wt" && fail "linked worktree must be refused"
  say "self-check: ok"
}

case $MODE in
  selfcheck) self_check ;;
  status) resolve_base; status ;;
  uninstall) resolve_base; uninstall ;;
  install) resolve_base; install ;;
esac
