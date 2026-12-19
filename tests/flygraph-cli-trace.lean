namespace FlygraphCliSpec

def hexDigit (c : Char) : Option Nat :=
  if '0' ≤ c && c ≤ '9' then some (c.toNat - '0'.toNat)
  else if 'a' ≤ c && c ≤ 'f' then some (10 + c.toNat - 'a'.toNat)
  else if 'A' ≤ c && c ≤ 'F' then some (10 + c.toNat - 'A'.toNat)
  else none

def hexDecodeChars : List Char → Option (List UInt8)
  | [] => some []
  | [_] => none
  | a :: b :: rest =>
    match hexDigit a, hexDigit b, hexDecodeChars rest with
    | some hi, some lo, some tail => some (UInt8.ofNat (hi * 16 + lo) :: tail)
    | _, _, _ => none

def hexDecode (s : String) : Option (List UInt8) :=
  hexDecodeChars (s.toList.filter fun c => c != ' ' && c != '\n' && c != '\r' && c != '\t')

def hexEncodeByte (b : UInt8) : String :=
  let digits := "0123456789abcdef".toList
  let n := b.toNat
  String.singleton (digits.getD (n / 16) '0') ++ String.singleton (digits.getD (n % 16) '0')

def hexEncode (bs : List UInt8) : String :=
  (bs.map hexEncodeByte).foldl (· ++ ·) ""

def bytesToString (bs : List UInt8) : String :=
  String.fromUTF8! ⟨bs.toArray⟩

def stringToBytes (s : String) : List UInt8 :=
  s.toUTF8.toList

def splitLines (s : String) : List String :=
  s.splitOn "\n"

def parseTraceEnv (lines : List String) : Option CliEnv :=
  match lines with
  | clockLine :: uuidLine :: dbLine :: argvLines =>
    match parseI64 clockLine with
    | none => none
    | some clock =>
      let envDb := if dbLine == "-" then none else some dbLine
      some { argv := argvLines.filter fun line => line != "", envDb := envDb, sysClock := clock, freshUuid := uuidLine }
  | _ => none

def renderTrace (out : CliOutput) : String :=
  toString out.exitCode.toNat ++ "\n" ++ out.stdout.getD "" ++ "\n" ++ out.stderr.getD ""

def runTrace (input : String) : String :=
  match hexDecode input with
  | none => hexEncode (stringToBytes "decode-error")
  | some bs =>
    match parseTraceEnv (splitLines (bytesToString bs)) with
    | none => hexEncode (stringToBytes "parse-error")
    | some env =>
      let result := stepCli { stores := [] } env
      hexEncode (stringToBytes (renderTrace result.2))

end FlygraphCliSpec

def main : IO Unit := do
  let stdin ← (← IO.getStdin).readToEnd
  IO.print (FlygraphCliSpec.runTrace stdin)
