namespace FlygraphCliSpec

open GraphStoreSpec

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

def decodeToken (s : String) : Option String :=
  match hexDecode s with
  | some bs => some (bytesToString bs)
  | none => none

def splitLines (s : String) : List String :=
  s.splitOn "\n"

def applyStoreLine (st : CliState) (line : String) : Option CliState :=
  match line.splitOn " " with
  | "STORE" :: pathHex :: "missing" :: [] =>
    match decodeToken pathHex with
    | some path => some (putStore st path .missing)
    | none => none
  | "STORE" :: pathHex :: "corrupt" :: msgHex :: [] =>
    match decodeToken pathHex, decodeToken msgHex with
    | some path, some msg => some (putStore st path (.corrupt msg))
    | _, _ => none
  | "STORE" :: pathHex :: "init" :: nowText :: [] =>
    match decodeToken pathHex, parseI64 nowText with
    | some path, some now => some (putStore st path (.valid (GraphState.init now)))
    | _, _ => none
  | _ => none

def parseCommandBlock (lines : List String) : Option (CliEnv × List String) :=
  match lines with
  | "CMD" :: clockLine :: uuidLine :: dbLine :: argcLine :: rest =>
    match parseI64 clockLine, argcLine.toNat? with
    | some clock, some argc =>
      if rest.length < argc then none
      else
        let argvHex := rest.take argc
        let tail := rest.drop argc
        match argvHex.mapM decodeToken with
        | none => none
        | some argv =>
          let envDb := if dbLine == "-" then none else decodeToken dbLine
          match uuidLine |> decodeToken, envDb with
          | some uuid, some db =>
            some ({ argv := argv, envDb := some db, sysClock := clock, freshUuid := uuid }, tail)
          | some uuid, none =>
            if dbLine == "-" then
              some ({ argv := argv, envDb := none, sysClock := clock, freshUuid := uuid }, tail)
            else none
          | none, _ => none
    | _, _ => none
  | _ => none

def renderTrace (out : CliOutput) : String :=
  toString out.exitCode.toNat ++ "\n" ++ out.stdout.getD "" ++ "\n" ++ out.stderr.getD ""

def runStepsFuel : Nat → CliState → List String → List String → Option String
  | 0, _, _, _ => none
  | _ + 1, _, [], acc => some (String.intercalate "\n---\n" acc.reverse)
  | fuel + 1, st, line :: rest, acc =>
    if line == "" then runStepsFuel fuel st rest acc
    else if line.startsWith "STORE " then
      match applyStoreLine st line with
      | some st' => runStepsFuel fuel st' rest acc
      | none => none
    else if line == "CMD" then
      match rest with
      | clockLine :: uuidLine :: dbLine :: argcLine :: more =>
        match argcLine.toNat? with
        | none => none
        | some argc =>
          if more.length < argc then none
          else
            match parseCommandBlock
                ("CMD" :: clockLine :: uuidLine :: dbLine :: argcLine :: more) with
            | none => none
            | some (env, _) =>
              let result := stepCli st env
              runStepsFuel fuel result.1 (more.drop argc) (renderTrace result.2 :: acc)
      | _ => none
    else none

def runSteps (st : CliState) (lines : List String) (acc : List String) : Option String :=
  runStepsFuel (lines.length + 1) st lines acc

def runTrace (input : String) : String :=
  match hexDecode input with
  | none => hexEncode (stringToBytes "decode-error")
  | some bs =>
    match runSteps { stores := [] } (splitLines (bytesToString bs)) [] with
    | none => hexEncode (stringToBytes "parse-error")
    | some out => hexEncode (stringToBytes out)

end FlygraphCliSpec

def main : IO Unit := do
  let stdin ← (← IO.getStdin).readToEnd
  IO.print (FlygraphCliSpec.runTrace stdin)
