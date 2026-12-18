#!/usr/bin/env bash
# Prints the total malloced (KB) and the live objects of the classes below in a saved
# `heap <pid>` output.
#
#   scripts/count-heap.sh --header      prints the CSV column names
#   scripts/count-heap.sh <heap.txt>    prints the counts, comma-separated
set -euo pipefail

# "column=exact class name as heap prints it" (several names separated by |).
CLASSES=(
  "OperationsLoop=std::__shared_ptr_emplace<reanimated::OperationsLoop>"
  "UpdatesRegistryManager=std::__shared_ptr_emplace<reanimated::UpdatesRegistryManager>"
  "CSSTransitionsRegistry=std::__shared_ptr_emplace<reanimated::css::CSSTransitionsRegistry>"
  "CSSAnimationsRegistry=std::__shared_ptr_emplace<reanimated::css::CSSAnimationsRegistry>"
  "ViewStylesRepository=std::__shared_ptr_emplace<reanimated::css::ViewStylesRepository>"
  "ReanimatedModuleProxy=std::__shared_ptr_emplace<reanimated::ReanimatedModuleProxy>"
  "REANodesManager=REANodesManager"
  "IOSUIScheduler=std::__shared_ptr_emplace<worklets::IOSUIScheduler>"
  "CADisplayLink=CADisplayLink"
  "CSSTransition=std::__shared_ptr_emplace<reanimated::css::CSSTransition>"
  "CSSAnimation=std::__shared_ptr_emplace<reanimated::css::CSSAnimation>"
  "RuntimeScheduler=facebook::react::RuntimeScheduler_Modern"
  "EXAppContext=EXAppContext"
  "HermesRuntime=facebook::hermes::(anonymous namespace)::HermesRuntimeImpl"
)

if [[ "${1:-}" == "--header" ]]; then
  printf '%s\n' malloc_kb "${CLASSES[@]%%=*}" | paste -sd, -
  exit 0
fi

DUMP=${1:?usage: count-heap.sh --header | <heap.txt>}
{
# Total malloced, from heap's "All zones: <n> nodes (<bytes> bytes)" line.
awk '/^All zones: [0-9]+ nodes \([0-9]+ bytes\)/ { gsub(/\(/, "", $5); printf "%d\n", $5 / 1024; exit }' "$DUMP"
for entry in "${CLASSES[@]}"; do
  # heap's rows: COUNT BYTES AVG CLASS_NAME TYPE BINARY. Strip the numbers and the last two columns.
  awk -v names="${entry#*=}" '
    BEGIN { split(names, wanted, "|"); for (i in wanted) want[wanted[i]] = 1 }
    /^ *[0-9]+ +[0-9]+ +[0-9.]+ / {
      name = $0
      sub(/^ *[0-9]+ +[0-9]+ +[0-9.]+ +/, "", name)
      sub(/ +(C\+\+|ObjC|Swift|CFType)? +[^ ]+$/, "", name)
      if (name in want) n += $1
    }
    END { print n + 0 }' "$DUMP"
done
} | paste -sd, -
