#!/usr/bin/env bash
# End-to-end check of the native shelf binary: import, search, edit and reindex (M1), then organize, undo, tags,
# duplicates and the trash (M2), then the MCP server and, when a model folder is given, semantic search (M3), then covers and
# the rpc server (M4, M25), then PDF to EPUB with a converter script of our own (M24: the command, undo).
# Usage: native.sh <path to shelf> <empty work directory>
# SHELF_E5_DIR (optional): folder with model.onnx and sentencepiece.bpe.model of multilingual-e5-small.
set -euo pipefail

BIN="$1"
WORK="$2"
FIXTURES="$(cd "$(dirname "$0")/../fixtures/derived" && pwd)"

mkdir -p "$WORK/incoming"
cp "$FIXTURES/epub3-isbn-series.epub" "$FIXTURES/Event Streams in Practice.pdf" "$WORK/incoming/"
cd "$WORK"

# The files and folders of the library, with hashes, without what changes by itself (index, journal).
snapshot() {
  (cd library && find . ! -path './.shelf/index.db*' ! -path './.shelf/journal*' \( -type d -o -type f \) | sort | while IFS= read -r p; do
    if [ -d "$p" ]; then echo "dir $p"; else echo "$(shasum -a 256 "$p" | cut -d' ' -f1) $p"; fi
  done)
}

echo "== M1: import, search, edit, reindex, scan"
"$BIN" init library
"$BIN" import incoming --library library | tee import.txt
grep -q "Imported 2 files: 1 new work, 1 added to an existing work" import.txt
"$BIN" search event --library library --json | tee search.json
grep -q '"total":1' search.json
ID="$(sed -E 's/.*"id":"([0-9A-Z]{26})".*/\1/' search.json)"
"$BIN" show "$ID" --library library | grep -q '^Event Streams in Practice$'
"$BIN" edit "$ID" --add-tag e2e --library library
"$BIN" stats --library library --json | grep -q '"works":1'
rm library/.shelf/index.db
"$BIN" reindex --library library
"$BIN" search e2e --library library | grep -q 'Event Streams in Practice'
"$BIN" scan --library library | grep -q 'unchanged'

echo "== M2: organize and undo (the exact initial state, by hash)"
"$BIN" organize --library library | grep -q 'Would move 1 file in 1 work' # the EPUB still has the name of the source
snapshot > before.txt
"$BIN" organize --library library --pattern '{author}/{title}.{ext}' | tee dry.txt
grep -q 'Would move 2 files in 1 work' dry.txt
snapshot | diff before.txt - # a dry run changes nothing
"$BIN" organize --apply --library library --pattern '{author}/{title}.{ext}' | grep -q 'Moved 2 files in 1 work'
"$BIN" search event --library library --json | grep -q '"total":1'
"$BIN" undo --library library | grep -q 'Reverted the last organize run'
snapshot | diff before.txt -
"$BIN" organize --library library --pattern '{nope}.{ext}' && { echo "an invalid pattern must fail"; exit 1; } || [ $? -eq 2 ]

echo "== M2: tags"
"$BIN" tag add bulk --query 'tag:e2e' --library library | grep -q "Added 'bulk' to 1 work"
"$BIN" tag rename bulk renamed --library library | grep -q "Renamed 'bulk' to 'renamed' in 1 work"
"$BIN" tag list --library library | grep -q 'renamed'
"$BIN" undo --library library | grep -q 'Reverted the last tag rename run'
"$BIN" tag list --library library | grep -q 'bulk'
"$BIN" tag rm bulk "$ID" --library library | grep -q "Removed 'bulk' from 1 work"

echo "== M2: duplicates and the trash"
EPUB="$(find library -name '*.epub' | head -n 1)"
cp "$EPUB" "${EPUB%.epub} (1).epub"
"$BIN" scan --library library > /dev/null
"$BIN" dupes --library library | grep -q 'identical files'
snapshot > dupes-before.txt
printf '\n' | "$BIN" dupes --interactive --library library | grep -q 'Moved 1 file to the trash'
[ ! -e "${EPUB%.epub} (1).epub" ]
"$BIN" trash empty --library library | grep -q 'Would delete 1 file'
"$BIN" undo --library library | grep -q 'Reverted the last dupes run'
snapshot | diff dupes-before.txt -
printf '\n' | "$BIN" dupes --interactive --library library > /dev/null
"$BIN" trash empty --yes --library library | grep -q 'Deleted 1 file'
"$BIN" dupes --library library | grep -q 'No duplicates.'

echo "== M3: MCP server (stdio handshake, tools, clean stdout)"
# A client keeps standard input open until it has its answers; the server ends when the input ends.
mcp_session() {
  {
    printf '%s\n' \
      '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"e2e","version":"1"}}}' \
      '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
      '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
      "$@"
    sleep 6
  } | "$BIN" mcp --library library 2> mcp-stderr.txt
}
mcp_session '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"search_books","arguments":{"query":"event"}}}' > mcp.txt
[ ! -s mcp-stderr.txt ] # logs go to stderr, and nothing is logged on a clean run
# every line of standard output is one JSON-RPC message
while IFS= read -r line; do case "$line" in '{'*'"jsonrpc":"2.0"'*'}') ;; *) echo "stray stdout line: $line"; exit 1;; esac; done < mcp.txt
for tool in search_books semantic_search get_book read_passage list_tags find_duplicates propose_organization add_tags remove_tags; do
  grep -q "\"name\":\"$tool\"" mcp.txt
done
grep -q 'Event Streams in Practice' mcp.txt

echo "== M4: covers (import made them; the web app shows them through the rpc server)"
# Covers: import made them (a rendered JPEG for the PDF); shelf covers has nothing left to do.
find library -name 'cover.jpg' | grep -q .
"$BIN" covers --library library | grep -q 'Created 0 covers'
"$BIN" covers --json --library library | grep -q '"created":0'

# A change over the rpc server is a change of the library: the command line sees it, and undo takes it back in one step.
BOOK="$(printf '%s\n' '{"id":1,"method":"works.browse","params":{"q":"format:pdf","limit":1}}' | "$BIN" rpc --library library | sed -n 's/.*"items":\[{"id":"\([^"]*\)".*/\1/p')"
printf '%s\n' "{\"id\":1,\"method\":\"works.setTags\",\"params\":{\"id\":\"$BOOK\",\"tags\":[\"e2e-rpc\"]}}" | "$BIN" rpc --library library | grep -q '"added":1'
"$BIN" tag list --library library | grep -q 'e2e-rpc'
"$BIN" undo --library library > /dev/null
if "$BIN" tag list --library library | grep -q 'e2e-rpc'; then echo "the tag of the rpc call is still there after undo"; exit 1; fi

# Duplicates: a copy is found and the command line keeps the exact state.
PDF="$(find library -name 'Event Streams in Practice.pdf' | head -n 1)"
cp "$PDF" "${PDF%.pdf} (2).pdf"
"$BIN" scan --library library > /dev/null
snapshot > dupes-before.txt
printf '%s\n' '{"id":1,"method":"duplicates.list"}' | "$BIN" rpc --library library | grep -q '"kind":"identical"'
rm "${PDF%.pdf} (2).pdf"
"$BIN" scan --library library > /dev/null

echo "== M5: MCP over Streamable HTTP (tools, token, loopback host, clean stdout)"
mcp_http_start() {
  env -i PATH=/usr/bin:/bin HOME="$PWD" "$BIN" mcp --http --library library --port 0 "$@" > mcp-http-out.txt 2> mcp-http-err.txt &
  MCP_PID=$!
  for _ in $(seq 1 100); do grep -q 'Listening on' mcp-http-err.txt && break; sleep 0.1; done
  grep -q 'Listening on' mcp-http-err.txt
  MCP_URL="$(sed -n 's#^Listening on \(http://[^ ]*\).*#\1#p' mcp-http-err.txt | head -n 1)"
  case "$MCP_URL" in */mcp) ;; *) echo "unexpected MCP address: $MCP_URL"; exit 1;; esac
}
mcp_http_stop() {
  kill -TERM "$MCP_PID"
  wait "$MCP_PID" # exit code 0: an orderly stop on SIGTERM
  [ ! -s mcp-http-out.txt ]
}
mcp_post() { # the header (or X-None), then the body
  curl -s -o mcp-http.txt -w '%{http_code}' -X POST "$MCP_URL" -H "$1" -H 'Content-Type: application/json' \
    -H 'Accept: application/json, text/event-stream' -d "$2"
}
LIST='{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
mcp_http_start
[ "$(mcp_post 'X-None: 1' "$LIST")" = 200 ]
for tool in search_books get_book read_passage list_tags add_tags propose_organization; do
  grep -q "\"name\":\"$tool\"" mcp-http.txt
done
[ "$(mcp_post 'X-None: 1' '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"search_books","arguments":{"query":"event"}}}')" = 200 ]
grep -q 'Event Streams in Practice' mcp-http.txt
[ "$(mcp_post 'Host: evil.example' "$LIST")" = 421 ]
mcp_http_stop

mcp_http_start --token s3cret
[ "$(mcp_post 'X-None: 1' "$LIST")" = 401 ]
[ "$(mcp_post 'Authorization: Bearer wrong' "$LIST")" = 401 ]
[ "$(mcp_post 'Authorization: Bearer s3cret' "$LIST")" = 200 ]
mcp_http_stop

echo "== M24: convert a PDF to an EPUB (the converter is a script of our own; shelf brings none)"
mkdir -p incoming-convert
cp "$FIXTURES/two-columns.pdf" incoming-convert/
"$BIN" import incoming-convert --library library | grep -q 'Imported 1 file: 1 new work'
"$BIN" search 'title:columns' --library library --json > convert-search.json
CID="$(sed -E 's/.*"id":"([0-9A-Z]{26})".*/\1/' convert-search.json)"
code=0
"$BIN" convert "$CID" --library library > /dev/null 2> convert-err.txt || code=$?
[ "$code" = 2 ] # no converter configured
grep -q 'convert.command' convert-err.txt
printf '#!/bin/sh\ncp "%s" "$2"\n' "$FIXTURES/Jane Doe - Quiet Systems (2004).epub" > fakeconv.sh
chmod +x fakeconv.sh
printf "convert.command = '%s/fakeconv.sh {input} {output}'\n" "$PWD" >> library/.shelf/config.toml
snapshot > convert-before.txt
"$BIN" convert "$CID" --library library | grep -q 'Converted two-columns.pdf to two-columns.epub'
[ -n "$(find library -name 'two-columns.epub')" ]
"$BIN" show "$CID" --library library | grep -q 'two-columns.epub'
code=0
"$BIN" convert "$CID" --library library > /dev/null 2> convert-err.txt || code=$?
[ "$code" = 2 ] # the work has an EPUB already
grep -q 'already has an EPUB' convert-err.txt
"$BIN" undo --library library | grep -q 'Reverted the last add run'
snapshot | diff convert-before.txt - # undo brings back the exact state
[ -z "$(find library -name 'two-columns.epub')" ]


echo "== M5: shell completion (the scripts come out of the binary)"
"$BIN" completion bash > completion.bash
"$BIN" completion zsh > completion.zsh
"$BIN" completion fish > completion.fish
grep -q 'complete -F _shelf shelf' completion.bash
grep -q '^#compdef shelf' completion.zsh
grep -q 'complete -c shelf' completion.fish
bash -n completion.bash
[ "$(bash --norc --noprofile -c 'source completion.bash; COMP_WORDS=(shelf ta); COMP_CWORD=1; _shelf; echo "${COMPREPLY[@]}"')" = tag ]
code=0
"$BIN" completion powershell > /dev/null 2> completion-err.txt || code=$?
[ "$code" = 2 ]

echo "== M25: rpc server (NDJSON on standard input and output, clean stdout, ends with its input)"
# The server answers one line per request and ends when its input ends; nothing else is written to standard output.
printf '%s\n' '{"id":1,"method":"status"}' '{"id":2,"method":"works.browse","params":{"limit":1}}' '{"id":3,"method":"nothing"}' \
  | "$BIN" rpc --library library > rpc.txt 2> rpc-stderr.txt
[ ! -s rpc-stderr.txt ]
[ "$(wc -l < rpc.txt | tr -d ' ')" = 3 ]
while IFS= read -r line; do case "$line" in '{"id":'*'}') ;; *) echo "stray rpc line: $line"; exit 1;; esac; done < rpc.txt
sed -n 1p rpc.txt | grep -q '"result":{"protocol":1,'
sed -n 2p rpc.txt | grep -q '"items":\['
sed -n 3p rpc.txt | grep -q '"error":{"kind":"Invalid"'
echo '{"id":1,"method":"status"}' | "$BIN" rpc --library library | grep -q '"protocol":1'

if [ -n "${SHELF_E5_DIR:-}" ]; then
  echo "== M3: model, embeddings, semantic search"
  "$BIN" model install "$SHELF_E5_DIR" --library library | grep -q 'multilingual-e5-small'
  "$BIN" reindex --embeddings --library library > embed.txt
  "$BIN" semantic 'Ströme von Ereignissen in der Praxis' --library library | tee semantic.txt
  grep -q 'Event Streams in Practice' semantic.txt
  "$BIN" semantic 'Ströme von Ereignissen in der Praxis' --chunks --hybrid --library library --json | grep -q '"locator":"page=1"'
  mcp_session '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"semantic_search","arguments":{"query":"Ströme von Ereignissen"}}}' > mcp-semantic.txt
  [ ! -s mcp-stderr.txt ]
  grep -q 'Event Streams in Practice' mcp-semantic.txt
else
  echo "SHELF_E5_DIR is not set: semantic search skipped"
fi
echo "end-to-end check passed"
