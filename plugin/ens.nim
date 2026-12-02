## ENS — an `.eth` name purchase, requested from Stauri.
##
## The plugin names the intent and shows the state. The account, the price, the
## password and both transactions belong to Stauri: the sandbox never sees them,
## and `ens_request_status` is the only thing it reads back.
##
## Exports (no arguments, JSON in and out):
##   ens_quote            {"name","years"} -> quote
##   ens_register_request {"name","years"} -> {"id"}
##   ens_request_status   {"id"}           -> request state
##
## The name rules are the purchase script's: 3–63 lowercase latin letters,
## digits or hyphens, no leading or trailing hyphen, `.eth` optional.

{.compile: "pdk.c".}

import jsonn

# --- extism:host/env -------------------------------------------------------

proc extism_alloc(n: uint64): uint64 {.importc, nodecl, header: "pdk.h".}
proc extism_free(off: uint64) {.importc, nodecl, header: "pdk.h".}
proc extism_length(off: uint64): uint64 {.importc, nodecl, header: "pdk.h".}
proc extism_load_u8(off: uint64): int32 {.importc, nodecl, header: "pdk.h".}
proc extism_store_u8(off: uint64, v: int32) {.importc, nodecl, header: "pdk.h".}
proc extism_input_length(): uint64 {.importc, nodecl, header: "pdk.h".}
proc extism_input_load_u8(i: uint64): int32 {.importc, nodecl, header: "pdk.h".}
proc extism_output_set(off, len: uint64) {.importc, nodecl, header: "pdk.h".}
proc extism_error_set(off: uint64) {.importc, nodecl, header: "pdk.h".}

# --- extism:host/user (the Stauri sandbox) ---------------------------------

proc host_ens_quote(off: uint64): uint64 {.importc: "stauri_ens_quote", nodecl, header: "pdk.h".}
proc host_ens_register_request(off: uint64): uint64 {.importc: "stauri_ens_register_request", nodecl, header: "pdk.h".}
proc host_ens_request_status(off: uint64): uint64 {.importc: "stauri_ens_request_status", nodecl, header: "pdk.h".}

# --- ABI plumbing ----------------------------------------------------------

proc readInput(): string =
  let n = extism_input_length()
  result = newString(int(n))
  var i = 0'u64
  while i < n:
    result[int(i)] = char(extism_input_load_u8(i))
    i += 1

proc writeBlock(off: uint64, payload: string) =
  var i = 0
  while i < payload.len:
    extism_store_u8(off + uint64(i), int32(ord(payload[i])))
    i += 1

proc readBlock(off: uint64): string =
  let n = extism_length(off)
  result = newString(int(n))
  var i = 0'u64
  while i < n:
    result[int(i)] = char(extism_load_u8(off + i))
    i += 1

proc callHost(fn: proc (off: uint64): uint64 {.nimcall.}, payload: string): string =
  let off = extism_alloc(uint64(payload.len))
  writeBlock(off, payload)
  let res = fn(off)
  extism_free(off)
  result = readBlock(res)
  extism_free(res)

proc output(s: string) =
  let off = extism_alloc(uint64(s.len))
  writeBlock(off, s)
  extism_output_set(off, uint64(s.len))

proc fail(msg: string) =
  let off = extism_alloc(uint64(msg.len))
  writeBlock(off, msg)
  extism_error_set(off)

# --- The name --------------------------------------------------------------

proc lowerAscii(c: char): char {.inline.} =
  if c in {'A'..'Z'}: char(ord(c) + 32) else: c

proc trimmed(s: string): string =
  var a = 0
  var b = s.len
  while a < b and s[a] in {' ', '\t', '\n', '\r'}: inc a
  while b > a and s[b - 1] in {' ', '\t', '\n', '\r'}: dec b
  s[a ..< b]

proc normalizeName(input: string): string =
  let raw = trimmed(input)
  result = newString(raw.len)
  for i in 0 ..< raw.len:
    result[i] = lowerAscii(raw[i])
  if result.len > 4 and result[result.len - 4 .. ^1] == ".eth":
    result.setLen(result.len - 4)

proc validLabel(label: string): bool =
  if label.len < 3 or label.len > 63: return false
  if label[0] == '-' or label[^1] == '-': return false
  for c in label:
    if not (c in {'a'..'z'} or c in {'0'..'9'} or c == '-'):
      return false
  true

proc payloadFor(input, name: string): string =
  ## Everything the host needs, and nothing rebuilt by guesswork: `domain`
  ## decides which registrar answers, and dropping it silently quoted `.eth`
  ## for a `.stateofus.eth` request.
  var years = findKeyDigits(input, "years")
  if years.len == 0:
    years = "1"
  var domain = findKeyString(input, "domain")
  if domain.len == 0:
    domain = "eth"
  "{\"name\":\"" & name & "\",\"years\":" & years &
    ",\"domain\":\"" & domain & "\"}"

proc requireLabel(input: string): string =
  result = normalizeName(findKeyString(input, "name"))
  if not validLabel(result):
    fail("имя должно быть 3–63 символа: строчные латинские буквы, цифры, дефис")
    result = ""

# --- Exports ---------------------------------------------------------------

proc ens_quote() {.exportc: "ens_quote", cdecl.} =
  let input = readInput()
  let name = requireLabel(input)
  if name.len == 0:
    return
  output(callHost(host_ens_quote, payloadFor(input, name)))

proc ens_register_request() {.exportc: "ens_register_request", cdecl.} =
  let input = readInput()
  let name = requireLabel(input)
  if name.len == 0:
    return
  output(callHost(host_ens_register_request, payloadFor(input, name)))

proc ens_request_status() {.exportc: "ens_request_status", cdecl.} =
  let id = findKeyString(readInput(), "id")
  if id.len == 0:
    fail("ens_request_status: id is required")
    return
  output(callHost(host_ens_request_status, "{\"id\":\"" & id & "\"}"))
