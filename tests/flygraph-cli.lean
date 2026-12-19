namespace FlygraphCliSpec

open GraphStoreSpec

def defaultDbPath : String := ".flygraph/flygraph.db"

def defaultLimit : Nat := 4294967295

def i64Min : Int := -9223372036854775808

def i64Max : Int := 9223372036854775807

def inI64 (n : Int) : Bool :=
  i64Min ≤ n && n ≤ i64Max

def checkedAddI64 (a b : Int) : Option Int :=
  let s := a + b
  if inI64 s then some s else none

def parseI64 (s : String) : Option Int :=
  match s.toInt? with
  | some n => if inI64 n then some n else none
  | none => none

def parseNat (s : String) : Option Nat :=
  match parseI64 s with
  | some n => if 0 ≤ n then some n.toNat else none
  | none => none

def parseNatLimit (s : String) : Option Nat :=
  match parseNat s with
  | some n => if n ≤ 4294967295 then some n else none
  | none => none

def parseEventId (s : String) : Option EventId :=
  parseNat s

inductive ExitCode where
  | ok
  | usageError
  | notFound
  | conflict
  | invariantViolation
  | storageError
  deriving DecidableEq, Repr

def ExitCode.toNat : ExitCode → Nat
  | .ok => 0
  | .usageError => 2
  | .notFound => 3
  | .conflict => 4
  | .invariantViolation => 5
  | .storageError => 6

def exitOfStoreError : StoreError → ExitCode
  | .notFound _ => .notFound
  | .claimConflict _ => .conflict
  | .invariantViolation _ => .invariantViolation
  | .storage _ => .storageError

def storeErrorMessage : StoreError → String
  | .invariantViolation m => m
  | .claimConflict m => m
  | .notFound m => m
  | .storage m => m

inductive OutputFormat where
  | text
  | json
  deriving DecidableEq, Repr

inductive StoreSlot where
  | missing
  | valid (s : GraphState)
  | corrupt (msg : String)
  deriving DecidableEq, Repr

structure CliState where
  stores : List (String × StoreSlot)
  deriving DecidableEq, Repr

structure CliEnv where
  argv : List String
  envDb : Option String
  sysClock : Timestamp
  freshUuid : ClaimId
  deriving DecidableEq, Repr

structure CliOutput where
  exitCode : ExitCode
  stdout : Option String
  stderr : Option String
  deriving DecidableEq, Repr

def terminate (s : String) : String :=
  if s.isEmpty then s else s ++ "\n"

def okOut (stdout : String) : CliOutput :=
  { exitCode := .ok, stdout := some (terminate stdout), stderr := none }

def dropPath (path : String) : List (String × StoreSlot) → List (String × StoreSlot)
  | [] => []
  | (p, slot) :: rest =>
    if p == path then dropPath path rest else (p, slot) :: dropPath path rest

def lookupStore (st : CliState) (path : String) : StoreSlot :=
  match st.stores.find? (fun e => e.1 == path) with
  | some e => e.2
  | none => .missing

def putStore (st : CliState) (path : String) (slot : StoreSlot) : CliState :=
  { stores := (path, slot) :: dropPath path st.stores }

structure UtilityFlags where
  db : Option String
  now : Option Timestamp
  format : OutputFormat
  deriving DecidableEq, Repr

inductive EdgeDir where
  | all
  | fromNode (nid : NodeId)
  | toNode (nid : NodeId)
  deriving DecidableEq, Repr

inductive ExpirySpec where
  | expiresAt (t : Timestamp)
  | ttl (delta : Int)
  deriving DecidableEq, Repr

inductive CliCmd where
  | storeInit (u : UtilityFlags)
  | storeClock (u : UtilityFlags)
  | vocabList (u : UtilityFlags)
  | vocabAdd (kind : Kind) (u : UtilityFlags)
  | vocabRetire (kind : Kind) (u : UtilityFlags)
  | nodeRecord (nodeId : NodeId) (kind : Kind) (value : Option String) (u : UtilityFlags)
  | nodeRetire (nodeId : NodeId) (u : UtilityFlags)
  | nodeGet (nodeId : NodeId) (u : UtilityFlags)
  | nodeList (allOf noneOf : List Kind) (limit : Nat) (u : UtilityFlags)
  | nodeUnclaimed (allOf noneOf : List Kind) (limit : Nat) (u : UtilityFlags)
  | nodeHistory (nodeId : NodeId) (u : UtilityFlags)
  | edgeRecord (edgeId : EdgeId) (src dst : NodeId) (kind : Kind) (u : UtilityFlags)
  | edgeRetire (edgeId : EdgeId) (src dst : NodeId) (u : UtilityFlags)
  | edgeGet (edgeId : EdgeId) (u : UtilityFlags)
  | edgeList (dir : EdgeDir) (u : UtilityFlags)
  | claimAcquire (nodeId : NodeId) (holder : String) (expiry : ExpirySpec)
      (claimId : Option ClaimId) (u : UtilityFlags)
  | claimRetire (claimId : ClaimId) (u : UtilityFlags)
  | claimTransfer (oldClaimId : ClaimId) (newHolder : String) (expiry : ExpirySpec)
      (claimId : Option ClaimId) (u : UtilityFlags)
  | claimList (u : UtilityFlags)
  | claimGet (nodeId : NodeId) (u : UtilityFlags)
  | claimHistory (nodeId : NodeId) (u : UtilityFlags)
  | eventList (after : EventId) (limit : Nat) (u : UtilityFlags)
  deriving DecidableEq, Repr

def CliCmd.utility : CliCmd → UtilityFlags
  | .storeInit u => u
  | .storeClock u => u
  | .vocabList u => u
  | .vocabAdd _ u => u
  | .vocabRetire _ u => u
  | .nodeRecord _ _ _ u => u
  | .nodeRetire _ u => u
  | .nodeGet _ u => u
  | .nodeList _ _ _ u => u
  | .nodeUnclaimed _ _ _ u => u
  | .nodeHistory _ u => u
  | .edgeRecord _ _ _ _ u => u
  | .edgeRetire _ _ _ u => u
  | .edgeGet _ u => u
  | .edgeList _ u => u
  | .claimAcquire _ _ _ _ u => u
  | .claimRetire _ u => u
  | .claimTransfer _ _ _ _ u => u
  | .claimList u => u
  | .claimGet _ u => u
  | .claimHistory _ u => u
  | .eventList _ _ u => u

def CliCmd.spaceName : CliCmd → String
  | .storeInit _ => "store"
  | .storeClock _ => "store"
  | .vocabList _ => "vocab"
  | .vocabAdd _ _ => "vocab"
  | .vocabRetire _ _ => "vocab"
  | .nodeRecord _ _ _ _ => "node"
  | .nodeRetire _ _ => "node"
  | .nodeGet _ _ => "node"
  | .nodeList _ _ _ _ => "node"
  | .nodeUnclaimed _ _ _ _ => "node"
  | .nodeHistory _ _ => "node"
  | .edgeRecord _ _ _ _ _ => "edge"
  | .edgeRetire _ _ _ _ => "edge"
  | .edgeGet _ _ => "edge"
  | .edgeList _ _ => "edge"
  | .claimAcquire _ _ _ _ _ => "claim"
  | .claimRetire _ _ => "claim"
  | .claimTransfer _ _ _ _ _ => "claim"
  | .claimList _ => "claim"
  | .claimGet _ _ => "claim"
  | .claimHistory _ _ => "claim"
  | .eventList _ _ _ => "event"

def CliCmd.actionName : CliCmd → String
  | .storeInit _ => "init"
  | .storeClock _ => "clock"
  | .vocabList _ => "list"
  | .vocabAdd _ _ => "add"
  | .vocabRetire _ _ => "retire"
  | .nodeRecord _ _ _ _ => "record"
  | .nodeRetire _ _ => "retire"
  | .nodeGet _ _ => "get"
  | .nodeList _ _ _ _ => "list"
  | .nodeUnclaimed _ _ _ _ => "unclaimed"
  | .nodeHistory _ _ => "history"
  | .edgeRecord _ _ _ _ _ => "record"
  | .edgeRetire _ _ _ _ => "retire"
  | .edgeGet _ _ => "get"
  | .edgeList _ _ => "list"
  | .claimAcquire _ _ _ _ _ => "acquire"
  | .claimRetire _ _ => "retire"
  | .claimTransfer _ _ _ _ _ => "transfer"
  | .claimList _ => "list"
  | .claimGet _ _ => "get"
  | .claimHistory _ _ => "history"
  | .eventList _ _ _ => "list"

def CliCmd.isRead : CliCmd → Bool
  | .storeInit _ => false
  | .storeClock _ => true
  | .vocabList _ => true
  | .vocabAdd _ _ => false
  | .vocabRetire _ _ => false
  | .nodeRecord _ _ _ _ => false
  | .nodeRetire _ _ => false
  | .nodeGet _ _ => true
  | .nodeList _ _ _ _ => true
  | .nodeUnclaimed _ _ _ _ => true
  | .nodeHistory _ _ => true
  | .edgeRecord _ _ _ _ _ => false
  | .edgeRetire _ _ _ _ => false
  | .edgeGet _ _ => true
  | .edgeList _ _ => true
  | .claimAcquire _ _ _ _ _ => false
  | .claimRetire _ _ => false
  | .claimTransfer _ _ _ _ _ => false
  | .claimList _ => true
  | .claimGet _ _ => true
  | .claimHistory _ _ => true
  | .eventList _ _ _ => true

def lowerHexChar (c : Char) : Char :=
  if 'A' ≤ c && c ≤ 'F' then Char.ofNat (c.toNat + 32) else c

def normalizeUuid (s : String) : String :=
  String.ofList (s.toList.map lowerHexChar)

def CliCmd.writeOp (cmd : CliCmd) (claimId : ClaimId) (expiresAt : Timestamp) : Option WriteOp :=
  match cmd with
  | .vocabAdd k _ => some (.addKind k)
  | .vocabRetire k _ => some (.retireKind k)
  | .nodeRecord nid k val _ => some (.recordNode nid k val)
  | .nodeRetire nid _ => some (.recordNode nid kRetired none)
  | .edgeRecord eid src dst k _ => some (.recordEdge eid src dst k)
  | .edgeRetire eid src dst _ => some (.recordEdge eid src dst kRetired)
  | .claimAcquire nid holder _ cid _ => some (.acquireClaim nid holder expiresAt (cid.getD (normalizeUuid claimId)))
  | .claimRetire cid _ => some (.retireClaim cid)
  | .claimTransfer old holder _ cid _ =>
      some (.transferClaim old holder expiresAt (cid.getD (normalizeUuid claimId)))
  | _ => none

inductive HelpTopic where
  | root
  | space (s : String)
  | leaf (s a : String)
  deriving DecidableEq, Repr

inductive Parsed where
  | help (topic : HelpTopic)
  | version
  | command (cmd : CliCmd)
  deriving DecidableEq, Repr

def isFlag (s : String) : Bool :=
  s.startsWith "--"

def isHexChar (c : Char) : Bool :=
  ('0' ≤ c && c ≤ '9') || ('a' ≤ c && c ≤ 'f') || ('A' ≤ c && c ≤ 'F')

def isUuid (s : String) : Bool :=
  let cs := s.toList
  cs.length == 36 &&
    (cs.take 8).all isHexChar && cs.getD 8 ' ' == '-' &&
    ((cs.drop 9).take 4).all isHexChar && cs.getD 13 ' ' == '-' &&
    ((cs.drop 14).take 4).all isHexChar && cs.getD 18 ' ' == '-' &&
    ((cs.drop 19).take 4).all isHexChar && cs.getD 23 ' ' == '-' &&
    ((cs.drop 24).take 12).all isHexChar

def takePositionals : List String → List String × List String
  | [] => ([], [])
  | x :: xs =>
    if isFlag x then ([], x :: xs)
    else
      let (ps, rest) := takePositionals xs
      (x :: ps, rest)

structure RawFlags where
  db : Option String
  now : Option Timestamp
  format : Option OutputFormat
  value : Option String
  allOf : List Kind
  noneOf : List Kind
  limit : Option Nat
  fromNode : Option NodeId
  toNode : Option NodeId
  expiresAt : Option Timestamp
  ttl : Option Int
  claimId : Option ClaimId
  after : Option EventId
  deriving DecidableEq, Repr

def emptyRaw : RawFlags :=
  { db := none, now := none, format := none, value := none, allOf := [], noneOf := [],
    limit := none, fromNode := none, toNode := none, expiresAt := none, ttl := none,
    claimId := none, after := none }

def parseFormat (s : String) : Option OutputFormat :=
  if s == "text" then some .text
  else if s == "json" then some .json
  else none

def setOnce {α : Type} (cur : Option α) (v : α) : Option (Option α) :=
  match cur with
  | none => some (some v)
  | some _ => none

def parseFlagList : List String → RawFlags → Option RawFlags
  | [], raw => some raw
  | flag :: rest, raw =>
    match flag, rest with
    | "--db", v :: more =>
      if v.isEmpty || isFlag v then none
      else
        match setOnce raw.db v with
        | some db => parseFlagList more { raw with db := db }
        | none => none
    | "--now", v :: more =>
      match parseI64 v, setOnce raw.now 0 with
      | some t, some _ => parseFlagList more { raw with now := some t }
      | _, _ => none
    | "--format", v :: more =>
      match parseFormat v, raw.format with
      | some fmt, none => parseFlagList more { raw with format := some fmt }
      | _, _ => none
    | "--value", v :: more =>
      match setOnce raw.value v with
      | some value => parseFlagList more { raw with value := value }
      | none => none
    | "--all-of", v :: more =>
      if isFlag v then none else parseFlagList more { raw with allOf := raw.allOf ++ [v] }
    | "--none-of", v :: more =>
      if isFlag v then none else parseFlagList more { raw with noneOf := raw.noneOf ++ [v] }
    | "--limit", v :: more =>
      match parseNatLimit v, raw.limit with
      | some n, none => parseFlagList more { raw with limit := some n }
      | _, _ => none
    | "--from", v :: more =>
      if isFlag v then none
      else
        match setOnce raw.fromNode v with
        | some fromNode => parseFlagList more { raw with fromNode := fromNode }
        | none => none
    | "--to", v :: more =>
      if isFlag v then none
      else
        match setOnce raw.toNode v with
        | some toNode => parseFlagList more { raw with toNode := toNode }
        | none => none
    | "--expires-at", v :: more =>
      match parseI64 v, raw.expiresAt with
      | some t, none => parseFlagList more { raw with expiresAt := some t }
      | _, _ => none
    | "--ttl", v :: more =>
      match parseI64 v, raw.ttl with
      | some t, none => parseFlagList more { raw with ttl := some t }
      | _, _ => none
    | "--claim-id", v :: more =>
      if !isUuid v then none
      else
        match setOnce raw.claimId (normalizeUuid v) with
        | some claimId => parseFlagList more { raw with claimId := claimId }
        | none => none
    | "--after", v :: more =>
      match parseEventId v, raw.after with
      | some n, none => parseFlagList more { raw with after := some n }
      | _, _ => none
    | _, _ => none

def utilityOf (raw : RawFlags) : UtilityFlags :=
  { db := raw.db, now := raw.now, format := raw.format.getD .json }

def noCommandFlags (raw : RawFlags) : Bool :=
  raw.value.isNone && raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.limit.isNone &&
    raw.fromNode.isNone && raw.toNode.isNone && raw.expiresAt.isNone && raw.ttl.isNone &&
    raw.claimId.isNone && raw.after.isNone

def expiryOf (raw : RawFlags) : Option ExpirySpec :=
  match raw.expiresAt, raw.ttl with
  | some t, none => some (.expiresAt t)
  | none, some d => some (.ttl d)
  | _, _ => none

def parseStore (action : String) (pos flags : List String) : Option CliCmd :=
  match parseFlagList flags emptyRaw with
  | none => none
  | some raw =>
    if !noCommandFlags raw then none
    else
      let u := utilityOf raw
      match action, pos with
      | "init", [] => some (.storeInit u)
      | "clock", [] => some (.storeClock u)
      | _, _ => none

def parseVocab (action : String) (pos flags : List String) : Option CliCmd :=
  match parseFlagList flags emptyRaw with
  | none => none
  | some raw =>
    if !noCommandFlags raw then none
    else
      let u := utilityOf raw
      match action, pos with
      | "list", [] => some (.vocabList u)
      | "add", [k] => some (.vocabAdd k u)
      | "retire", [k] => some (.vocabRetire k u)
      | _, _ => none

def parseNode (action : String) (pos flags : List String) : Option CliCmd :=
  match parseFlagList flags emptyRaw with
  | none => none
  | some raw =>
    let u := utilityOf raw
    match action, pos with
    | "record", [nid, k] =>
      if raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.limit.isNone && raw.fromNode.isNone &&
          raw.toNode.isNone && raw.expiresAt.isNone && raw.ttl.isNone && raw.claimId.isNone &&
          raw.after.isNone then
        some (.nodeRecord nid k raw.value u)
      else none
    | "retire", [nid] =>
      if noCommandFlags raw then some (.nodeRetire nid u) else none
    | "get", [nid] =>
      if noCommandFlags raw then some (.nodeGet nid u) else none
    | "list", [] =>
      if raw.value.isNone && raw.fromNode.isNone && raw.toNode.isNone && raw.expiresAt.isNone &&
          raw.ttl.isNone && raw.claimId.isNone && raw.after.isNone then
        some (.nodeList raw.allOf raw.noneOf (raw.limit.getD defaultLimit) u)
      else none
    | "unclaimed", [] =>
      if raw.value.isNone && raw.fromNode.isNone && raw.toNode.isNone && raw.expiresAt.isNone &&
          raw.ttl.isNone && raw.claimId.isNone && raw.after.isNone then
        some (.nodeUnclaimed raw.allOf raw.noneOf (raw.limit.getD defaultLimit) u)
      else none
    | "history", [nid] =>
      if noCommandFlags raw then some (.nodeHistory nid u) else none
    | _, _ => none

def parseEdge (action : String) (pos flags : List String) : Option CliCmd :=
  match parseFlagList flags emptyRaw with
  | none => none
  | some raw =>
    let u := utilityOf raw
    match action, pos with
    | "record", [eid, src, dst, k] =>
      if noCommandFlags raw then some (.edgeRecord eid src dst k u) else none
    | "retire", [eid, src, dst] =>
      if noCommandFlags raw then some (.edgeRetire eid src dst u) else none
    | "get", [eid] =>
      if noCommandFlags raw then some (.edgeGet eid u) else none
    | "list", [] =>
      if raw.value.isNone && raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.limit.isNone &&
          raw.expiresAt.isNone && raw.ttl.isNone && raw.claimId.isNone && raw.after.isNone then
        match raw.fromNode, raw.toNode with
        | none, none => some (.edgeList .all u)
        | some nid, none => some (.edgeList (.fromNode nid) u)
        | none, some nid => some (.edgeList (.toNode nid) u)
        | some _, some _ => none
      else none
    | _, _ => none

def parseClaim (action : String) (pos flags : List String) : Option CliCmd :=
  match parseFlagList flags emptyRaw with
  | none => none
  | some raw =>
    let u := utilityOf raw
    match action, pos with
    | "acquire", [nid, holder] =>
      if raw.value.isNone && raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.limit.isNone &&
          raw.fromNode.isNone && raw.toNode.isNone && raw.after.isNone then
        match expiryOf raw with
        | some exp => some (.claimAcquire nid holder exp raw.claimId u)
        | none => none
      else none
    | "retire", [cid] =>
      if isUuid cid && noCommandFlags raw then some (.claimRetire (normalizeUuid cid) u) else none
    | "transfer", [oldCid, holder] =>
      if isUuid oldCid && raw.value.isNone && raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.limit.isNone &&
          raw.fromNode.isNone && raw.toNode.isNone && raw.after.isNone then
        match expiryOf raw with
        | some exp => some (.claimTransfer (normalizeUuid oldCid) holder exp raw.claimId u)
        | none => none
      else none
    | "list", [] =>
      if noCommandFlags raw then some (.claimList u) else none
    | "get", [nid] =>
      if noCommandFlags raw then some (.claimGet nid u) else none
    | "history", [nid] =>
      if noCommandFlags raw then some (.claimHistory nid u) else none
    | _, _ => none

def parseEvent (action : String) (pos flags : List String) : Option CliCmd :=
  match parseFlagList flags emptyRaw with
  | none => none
  | some raw =>
    let u := utilityOf raw
    match action, pos with
    | "list", [] =>
      if raw.value.isNone && raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.fromNode.isNone &&
          raw.toNode.isNone && raw.expiresAt.isNone && raw.ttl.isNone && raw.claimId.isNone then
        some (.eventList (raw.after.getD 0) (raw.limit.getD defaultLimit) u)
      else none
    | _, _ => none

def parsedFor (space action : String) (pos flags : List String) : Option CliCmd :=
  match space with
  | "store" => parseStore action pos flags
  | "vocab" => parseVocab action pos flags
  | "node" => parseNode action pos flags
  | "edge" => parseEdge action pos flags
  | "claim" => parseClaim action pos flags
  | "event" => parseEvent action pos flags
  | _ => none

def parseCommand (space action : String) (rest : List String) : Option CliCmd :=
  match parsedFor space action (takePositionals rest).1 (takePositionals rest).2 with
  | some cmd =>
    if cmd.spaceName == space && cmd.actionName == action then some cmd else none
  | none => none

def isHelpSpace (s : String) : Bool :=
  s == "store" || s == "vocab" || s == "node" || s == "edge" || s == "claim" || s == "event"

def isHelpLeaf (s a : String) : Bool :=
  match s, a with
  | "store", "init" => true
  | "store", "clock" => true
  | "vocab", "list" => true
  | "vocab", "add" => true
  | "vocab", "retire" => true
  | "node", "record" => true
  | "node", "retire" => true
  | "node", "get" => true
  | "node", "list" => true
  | "node", "unclaimed" => true
  | "node", "history" => true
  | "edge", "record" => true
  | "edge", "retire" => true
  | "edge", "get" => true
  | "edge", "list" => true
  | "claim", "acquire" => true
  | "claim", "retire" => true
  | "claim", "transfer" => true
  | "claim", "list" => true
  | "claim", "get" => true
  | "claim", "history" => true
  | "event", "list" => true
  | _, _ => false

def parseHelp : List String → Option HelpTopic
  | "--help" :: [] => some .root
  | "init" :: "--help" :: [] => some (.leaf "store" "init")
  | space :: "--help" :: [] =>
    if isHelpSpace space then some (.space space) else none
  | space :: action :: "--help" :: [] =>
    if isHelpLeaf space action then some (.leaf space action) else none
  | _ => none

def parseArgs (argv : List String) : Except ExitCode Parsed :=
  match parseHelp argv with
  | some topic => .ok (.help topic)
  | none =>
    match argv with
    | "--version" :: [] => .ok .version
    | "init" :: rest =>
      match parseStore "init" (takePositionals rest).1 (takePositionals rest).2 with
      | some cmd => .ok (.command cmd)
      | none => .error .usageError
    | space :: action :: rest =>
      match parseCommand space action rest with
      | some cmd => .ok (.command cmd)
      | none => .error .usageError
    | _ => .error .usageError

def resolveTarget (env : CliEnv) (u : UtilityFlags) : String :=
  match u.db with
  | some path => path
  | none =>
    match env.envDb with
    | some path => path
    | none => defaultDbPath

def resolveNow (env : CliEnv) (u : UtilityFlags) : Timestamp :=
  match u.now with
  | some t => t
  | none => env.sysClock

def resolveExpiry (now : Timestamp) : ExpirySpec → Option Timestamp
  | .expiresAt t => some t
  | .ttl d => checkedAddI64 now d

def hexNibble (n : Nat) : Char :=
  ("0123456789abcdef".toList).getD n '0'

def jsonEscapeChar (c : Char) : String :=
  if c == '"' then "\\\""
  else if c == '\\' then "\\\\"
  else if c == Char.ofNat 8 then "\\b"
  else if c == Char.ofNat 12 then "\\f"
  else if c == '\n' then "\\n"
  else if c == '\r' then "\\r"
  else if c == '\t' then "\\t"
  else if c.toNat < 32 then
    "\\u00" ++ String.singleton (hexNibble (c.toNat / 16)) ++
      String.singleton (hexNibble (c.toNat % 16))
  else String.singleton c

def jsonEscape (s : String) : String :=
  "\"" ++ (s.toList.map jsonEscapeChar).foldl (· ++ ·) "" ++ "\""

def jsonNull : String := "null"

def jsonOptString : Option String → String
  | some v => jsonEscape v
  | none => jsonNull

def renderValueText : Option String → String
  | some v => v
  | none => "-"

def renderNodeText (r : NodeRow) : String :=
  s!"{r.eventId} {r.nodeId} {r.kind} {renderValueText r.value}"

def renderEdgeText (r : EdgeRow) : String :=
  s!"{r.eventId} {r.edgeId} {r.srcNodeId} {r.dstNodeId} {r.kind}"

def renderClaimText (r : ClaimRow) : String :=
  s!"{r.eventId} {r.claimId} {r.nodeId} {r.holder} {r.kind} {r.expiresAt}"

def renderChangeText : Change → String
  | .vocab r =>
    let action := match r.action with | .add => "add" | .retire => "retire"
    s!"vocab {r.eventId} {r.kind} {action} {r.version}"
  | .node r => s!"node {renderNodeText r}"
  | .edge r => s!"edge {renderEdgeText r}"
  | .claim r => s!"claim {renderClaimText r}"

def renderNodeJson (r : NodeRow) : String :=
  "{\"event_id\":" ++ toString r.eventId ++ ",\"node_id\":" ++ jsonEscape r.nodeId ++
    ",\"kind\":" ++ jsonEscape r.kind ++ ",\"value\":" ++ jsonOptString r.value ++ "}"

def renderEdgeJson (r : EdgeRow) : String :=
  "{\"event_id\":" ++ toString r.eventId ++ ",\"edge_id\":" ++ jsonEscape r.edgeId ++
    ",\"src_node_id\":" ++ jsonEscape r.srcNodeId ++ ",\"dst_node_id\":" ++
    jsonEscape r.dstNodeId ++ ",\"kind\":" ++ jsonEscape r.kind ++ "}"

def renderClaimJson (r : ClaimRow) : String :=
  "{\"event_id\":" ++ toString r.eventId ++ ",\"claim_id\":" ++ jsonEscape r.claimId ++
    ",\"node_id\":" ++ jsonEscape r.nodeId ++ ",\"holder\":" ++ jsonEscape r.holder ++
    ",\"kind\":" ++ jsonEscape r.kind ++ ",\"expires_at\":" ++ toString r.expiresAt ++ "}"

def renderChangeJson : Change → String
  | .vocab r =>
    let action := match r.action with | .add => "add" | .retire => "retire"
    "{\"type\":\"vocab\",\"event_id\":" ++ toString r.eventId ++ ",\"kind\":" ++
      jsonEscape r.kind ++ ",\"action\":" ++ jsonEscape action ++ ",\"version\":" ++
      toString r.version ++ "}"
  | .node r =>
    "{\"type\":\"node\",\"event_id\":" ++ toString r.eventId ++ ",\"node_id\":" ++
      jsonEscape r.nodeId ++ ",\"kind\":" ++ jsonEscape r.kind ++ ",\"value\":" ++
      jsonOptString r.value ++ "}"
  | .edge r =>
    "{\"type\":\"edge\",\"event_id\":" ++ toString r.eventId ++ ",\"edge_id\":" ++
      jsonEscape r.edgeId ++ ",\"src_node_id\":" ++ jsonEscape r.srcNodeId ++
      ",\"dst_node_id\":" ++ jsonEscape r.dstNodeId ++ ",\"kind\":" ++ jsonEscape r.kind ++ "}"
  | .claim r =>
    "{\"type\":\"claim\",\"event_id\":" ++ toString r.eventId ++ ",\"claim_id\":" ++
      jsonEscape r.claimId ++ ",\"node_id\":" ++ jsonEscape r.nodeId ++ ",\"holder\":" ++
      jsonEscape r.holder ++ ",\"kind\":" ++ jsonEscape r.kind ++ ",\"expires_at\":" ++
      toString r.expiresAt ++ "}"

def joinLines (xs : List String) : String :=
  "\n".intercalate xs

def jsonArray (xs : List String) : String :=
  "[" ++ ",".intercalate xs ++ "]"

def formatLines (fmt : OutputFormat) (text : List String) (json : List String) : String :=
  match fmt with
  | .text => joinLines text
  | .json => jsonArray json

def exitHelpLines : List String :=
  ["0 ok", "2 usage", "3 not found", "4 conflict", "5 invariant", "6 storage"]

def globalFlagLines : List String :=
  [ "--db <path> default .flygraph/flygraph.db"
  , "--now <i64>"
  , "--format text|json default json"
  , "--help"
  , "--version" ]

def rootHelpLines : List String :=
  [ "flygraph"
  , "init"
  , "store init"
  , "store clock"
  , "vocab list"
  , "vocab add <kind>"
  , "vocab retire <kind>"
  , "node record <node_id> <kind>"
  , "node retire <node_id>"
  , "node get <node_id>"
  , "node list"
  , "node unclaimed"
  , "node history <node_id>"
  , "edge record <edge_id> <src_node_id> <dst_node_id> <kind>"
  , "edge retire <edge_id> <src_node_id> <dst_node_id>"
  , "edge get <edge_id>"
  , "edge list"
  , "claim acquire <node_id> <holder>"
  , "claim retire <claim_id>"
  , "claim transfer <claim_id> <holder>"
  , "claim list"
  , "claim get <node_id>"
  , "claim history <node_id>"
  , "event list" ] ++ globalFlagLines ++ exitHelpLines

def spaceHelpLines : String → List String
  | "store" => ["store", "init", "clock"]
  | "vocab" => ["vocab", "list", "add <kind>", "retire <kind>"]
  | "node" =>
    ["node", "record <node_id> <kind>", "retire <node_id>", "get <node_id>", "list",
      "unclaimed", "history <node_id>"]
  | "edge" =>
    ["edge", "record <edge_id> <src_node_id> <dst_node_id> <kind>",
      "retire <edge_id> <src_node_id> <dst_node_id>", "get <edge_id>", "list"]
  | "claim" =>
    ["claim", "acquire <node_id> <holder>", "retire <claim_id>",
      "transfer <claim_id> <holder>", "list", "get <node_id>", "history <node_id>"]
  | "event" => ["event", "list"]
  | s => [s]

def leafUsageLine : String → String → String
  | "store", "init" => "store init"
  | "store", "clock" => "store clock"
  | "vocab", "list" => "vocab list"
  | "vocab", "add" => "vocab add <kind>"
  | "vocab", "retire" => "vocab retire <kind>"
  | "node", "record" => "node record <node_id> <kind>"
  | "node", "retire" => "node retire <node_id>"
  | "node", "get" => "node get <node_id>"
  | "node", "list" => "node list"
  | "node", "unclaimed" => "node unclaimed"
  | "node", "history" => "node history <node_id>"
  | "edge", "record" => "edge record <edge_id> <src_node_id> <dst_node_id> <kind>"
  | "edge", "retire" => "edge retire <edge_id> <src_node_id> <dst_node_id>"
  | "edge", "get" => "edge get <edge_id>"
  | "edge", "list" => "edge list"
  | "claim", "acquire" => "claim acquire <node_id> <holder>"
  | "claim", "retire" => "claim retire <claim_id>"
  | "claim", "transfer" => "claim transfer <claim_id> <holder>"
  | "claim", "list" => "claim list"
  | "claim", "get" => "claim get <node_id>"
  | "claim", "history" => "claim history <node_id>"
  | "event", "list" => "event list"
  | s, a => s ++ " " ++ a

def leafFlagLines : String → String → List String
  | "node", "record" => ["--value <string>"]
  | "node", "list" =>
    ["--all-of <kind>", "--none-of <kind>", "--limit <nat> default 4294967295"]
  | "node", "unclaimed" =>
    ["--all-of <kind>", "--none-of <kind>", "--limit <nat> default 4294967295"]
  | "edge", "list" => ["--from <node_id>", "--to <node_id>"]
  | "claim", "acquire" => ["--ttl <i64>", "--expires-at <i64>", "--claim-id <uuid>"]
  | "claim", "transfer" => ["--ttl <i64>", "--expires-at <i64>", "--claim-id <uuid>"]
  | "event", "list" =>
    ["--after <nat> default 0", "--limit <nat> default 4294967295"]
  | _, _ => []

def helpText : HelpTopic → String
  | .root => joinLines rootHelpLines
  | .space s => joinLines (spaceHelpLines s)
  | .leaf s a =>
    joinLines ([leafUsageLine s a] ++ leafFlagLines s a ++ globalFlagLines ++ exitHelpLines)

def versionText : String :=
  "flygraph 0.1.0"

def renderWriteOk (fmt : OutputFormat) (eid : EventId) : String :=
  match fmt with
  | .text => toString eid
  | .json => "{\"event_id\":" ++ toString eid ++ "}"

def renderClaimWriteOk (fmt : OutputFormat) (eid : EventId) (claimId : ClaimId) : String :=
  match fmt with
  | .text => toString eid ++ " " ++ claimId
  | .json =>
    "{\"event_id\":" ++ toString eid ++ ",\"claim_id\":" ++ jsonEscape claimId ++ "}"

def requestedFormatGo (fmt : OutputFormat) : List String → OutputFormat
  | [] => fmt
  | "--format" :: "text" :: rest => requestedFormatGo .text rest
  | "--format" :: "json" :: rest => requestedFormatGo .json rest
  | _ :: rest => requestedFormatGo fmt rest

def requestedFormat (argv : List String) : OutputFormat :=
  requestedFormatGo .json argv

def errorKind : ExitCode → String
  | .ok => "OK"
  | .usageError => "USAGE"
  | .notFound => "NOT_FOUND"
  | .conflict => "CONFLICT"
  | .invariantViolation => "INVARIANT"
  | .storageError => "STORAGE"

def stripKindPrefix (code : ExitCode) (msg : String) : String :=
  let p := errorKind code ++ ": "
  if msg.startsWith p then String.ofList (msg.toList.drop p.length) else msg

def renderError (fmt : OutputFormat) (code : ExitCode) (msg : String) : String :=
  match fmt with
  | .text => msg
  | .json =>
    "{\"code\":" ++ jsonEscape (errorKind code) ++
      ",\"exit_code\":" ++ toString code.toNat ++
      ",\"message\":" ++ jsonEscape (stripKindPrefix code msg) ++ "}"

def errOut (fmt : OutputFormat) (code : ExitCode) (msg : String) : CliOutput :=
  { exitCode := code, stdout := none, stderr := some (terminate (renderError fmt code msg)) }

def renderInitOk (fmt : OutputFormat) (path : String) : String :=
  match fmt with
  | .text => path
  | .json => "{\"path\":" ++ jsonEscape path ++ "}"

def execRead (s : GraphState) (now : Timestamp) (cmd : CliCmd) : String :=
  let fmt := cmd.utility.format
  match cmd with
  | .storeClock _ =>
    match fmt with
    | .text => toString s.lastRecordedAt
    | .json => "{\"last_recorded_at\":" ++ toString s.lastRecordedAt ++ "}"
  | .vocabList _ =>
    match fmt with
    | .text => joinLines (toString s.vocabVersion :: s.activeVocabulary)
    | .json =>
      "{\"version\":" ++ toString s.vocabVersion ++ ",\"kinds\":" ++
        jsonArray (s.activeVocabulary.map jsonEscape) ++ "}"
  | .nodeGet nid _ =>
    let rows := s.nodeById nid
    formatLines fmt (rows.map renderNodeText) (rows.map renderNodeJson)
  | .nodeList allOf noneOf limit _ =>
    let rows :=
      if allOf.isEmpty && noneOf.isEmpty && limit == defaultLimit then s.activeNodes
      else s.nodesByKinds allOf noneOf limit
    formatLines fmt (rows.map renderNodeText) (rows.map renderNodeJson)
  | .nodeUnclaimed allOf noneOf limit _ =>
    let rows := s.unclaimedNodes allOf noneOf now limit
    formatLines fmt (rows.map renderNodeText) (rows.map renderNodeJson)
  | .nodeHistory nid _ =>
    let rows := s.nodeHistory nid
    formatLines fmt
      (rows.map fun p => s!"{p.1} {renderNodeText p.2}")
      (rows.map fun p =>
        "{\"recorded_at\":" ++ toString p.1 ++ ",\"row\":" ++ renderNodeJson p.2 ++ "}")
  | .edgeGet eid _ =>
    match s.edgeById eid, fmt with
    | some r, .text => renderEdgeText r
    | none, .text => ""
    | some r, .json => renderEdgeJson r
    | none, .json => jsonNull
  | .edgeList dir _ =>
    let rows :=
      match dir with
      | .all => s.activeEdges
      | .fromNode nid => s.edgesFrom nid
      | .toNode nid => s.edgesTo nid
    formatLines fmt (rows.map renderEdgeText) (rows.map renderEdgeJson)
  | .claimList _ =>
    let rows := s.activeClaims now
    formatLines fmt (rows.map renderClaimText) (rows.map renderClaimJson)
  | .claimGet nid _ =>
    match s.leaseOn nid now, fmt with
    | some r, .text => renderClaimText r
    | none, .text => ""
    | some r, .json => renderClaimJson r
    | none, .json => jsonNull
  | .claimHistory nid _ =>
    let rows := s.claimHistory nid
    formatLines fmt
      (rows.map fun p => s!"{p.1} {renderClaimText p.2}")
      (rows.map fun p =>
        "{\"recorded_at\":" ++ toString p.1 ++ ",\"row\":" ++ renderClaimJson p.2 ++ "}")
  | .eventList after limit _ =>
    let rows := s.eventsAfter after limit
    formatLines fmt
      (rows.map fun p => s!"{p.1} {renderChangeText p.2}")
      (rows.map fun p =>
        "{\"recorded_at\":" ++ toString p.1 ++ ",\"change\":" ++ renderChangeJson p.2 ++ "}")
  | _ => ""

def execWrite (st : CliState) (path : String) (s : GraphState) (now : Timestamp)
    (fresh : ClaimId) (cmd : CliCmd) : CliState × CliOutput :=
  let fmt := cmd.utility.format
  match cmd with
  | .claimAcquire _ _ exp cid _ =>
    match resolveExpiry now exp with
    | none => (st, errOut fmt .usageError "USAGE: now + ttl overflow")
    | some expiresAt =>
      match cmd.writeOp fresh expiresAt with
      | none => (st, errOut fmt .usageError "USAGE: invalid write")
      | some op =>
        match step s now op with
        | .ok (eid, s') =>
          (putStore st path (.valid s'),
            okOut (renderClaimWriteOk fmt eid (cid.getD (normalizeUuid fresh))))
        | .error e => (st, errOut fmt (exitOfStoreError e) (storeErrorMessage e))
  | .claimTransfer _ _ exp cid _ =>
    match resolveExpiry now exp with
    | none => (st, errOut fmt .usageError "USAGE: now + ttl overflow")
    | some expiresAt =>
      match cmd.writeOp fresh expiresAt with
      | none => (st, errOut fmt .usageError "USAGE: invalid write")
      | some op =>
        match step s now op with
        | .ok (eid, s') =>
          (putStore st path (.valid s'),
            okOut (renderClaimWriteOk fmt eid (cid.getD (normalizeUuid fresh))))
        | .error e => (st, errOut fmt (exitOfStoreError e) (storeErrorMessage e))
  | _ =>
    match cmd.writeOp fresh 0 with
    | none => (st, errOut fmt .usageError "USAGE: invalid write")
    | some op =>
      match step s now op with
      | .ok (eid, s') => (putStore st path (.valid s'), okOut (renderWriteOk fmt eid))
      | .error e => (st, errOut fmt (exitOfStoreError e) (storeErrorMessage e))

def openStore (st : CliState) (path : String) (cmd : CliCmd) (_now : Timestamp) :
    Except (ExitCode × String) (CliState × StoreSlot) :=
  match cmd, lookupStore st path with
  | .storeInit _, .missing =>
    let s := GraphState.init 0
    .ok (putStore st path (.valid s), .valid s)
  | .storeInit _, .valid s => .ok (st, .valid s)
  | .storeInit _, .corrupt msg => .error (.storageError, msg)
  | _, .missing => .error (.notFound, "NOT_FOUND: database does not exist")
  | _, .corrupt msg => .error (.storageError, msg)
  | _, .valid s => .ok (st, .valid s)

def execCmd (st : CliState) (env : CliEnv) (cmd : CliCmd) (path : String) (now : Timestamp)
    (slot : StoreSlot) : CliState × CliOutput :=
  match cmd, slot with
  | .storeInit u, .valid _ => (st, okOut (renderInitOk u.format path))
  | _, .valid s =>
    if cmd.isRead then (st, okOut (execRead s now cmd))
    else execWrite st path s now env.freshUuid cmd
  | _, .missing => (st, errOut cmd.utility.format .notFound "NOT_FOUND: database does not exist")
  | _, .corrupt msg => (st, errOut cmd.utility.format .storageError msg)

def runCommand (st : CliState) (env : CliEnv) (cmd : CliCmd) : CliState × CliOutput :=
  let path := resolveTarget env cmd.utility
  let now := resolveNow env cmd.utility
  match openStore st path cmd now with
  | .error (code, msg) => (st, errOut cmd.utility.format code msg)
  | .ok (st', slot) => execCmd st' env cmd path now slot

def stepCli (st : CliState) (env : CliEnv) : CliState × CliOutput :=
  match parseArgs env.argv with
  | .error _ =>
    (st, errOut (requestedFormat env.argv) .usageError "USAGE: invalid arguments")
  | .ok (.help topic) => (st, okOut (helpText topic))
  | .ok .version => (st, okOut versionText)
  | .ok (.command cmd) => runCommand st env cmd

def commandPath (env : CliEnv) : Option String :=
  match parseArgs env.argv with
  | .ok (.command cmd) => some (resolveTarget env cmd.utility)
  | _ => none

def CliWellFormed (st : CliState) : Prop :=
  ∀ path s, lookupStore st path = .valid s → WellFormed s

def CliReachable (st : CliState) : Prop :=
  ∀ path s, lookupStore st path = .valid s → Reachable s

def StreamOk (o : CliOutput) : Prop :=
  (o.exitCode = .ok ↔ o.stderr = none ∧ o.stdout.isSome) ∧
    (o.exitCode ≠ .ok → o.stdout = none ∧ o.stderr.isSome)

def StoreErrorExitBijection : Prop :=
  (∀ e : StoreError,
      (exitOfStoreError e).toNat = 3 ∨ (exitOfStoreError e).toNat = 4 ∨
        (exitOfStoreError e).toNat = 5 ∨ (exitOfStoreError e).toNat = 6) ∧
    (∀ c : ExitCode,
      c.toNat = 3 ∨ c.toNat = 4 ∨ c.toNat = 5 ∨ c.toNat = 6 →
        ∃ e : StoreError, exitOfStoreError e = c) ∧
    (∀ e1 e2 : StoreError,
      exitOfStoreError e1 = exitOfStoreError e2 →
        (match e1, e2 with
        | .notFound _, .notFound _ => True
        | .claimConflict _, .claimConflict _ => True
        | .invariantViolation _, .invariantViolation _ => True
        | .storage _, .storage _ => True
        | _, _ => False))

def slotAppendOnly : StoreSlot → StoreSlot → Prop
  | .valid s, .valid s' => IsAppendOnly s s'
  | .missing, .valid _ => True
  | slot, slot' => slot = slot'

theorem dropPath_cons_eq (path : String) (slot : StoreSlot) (rest : List (String × StoreSlot)) :
    dropPath path ((path, slot) :: rest) = dropPath path rest := by
  simp [dropPath]

theorem dropPath_cons_ne (path p : String) (slot : StoreSlot) (rest : List (String × StoreSlot))
    (h : p ≠ path) :
    dropPath path ((p, slot) :: rest) = (p, slot) :: dropPath path rest := by
  simp [dropPath, h]

theorem dropPath_find_self (path : String) (xs : List (String × StoreSlot)) :
    (dropPath path xs).find? (fun e => e.1 == path) = none := by
  induction xs with
  | nil =>
    rfl
  | cons x rest ih =>
    obtain ⟨p, slot⟩ := x
    by_cases hp : p = path
    · rw [hp, dropPath_cons_eq]
      exact ih
    · rw [dropPath_cons_ne path p slot rest hp]
      have hbeq : (p == path) = false := beq_eq_false_iff_ne.mpr hp
      simp [List.find?, hbeq, ih]

theorem dropPath_find_other (path other : String) (hne : other ≠ path)
    (xs : List (String × StoreSlot)) :
    (dropPath path xs).find? (fun e => e.1 == other) =
      xs.find? (fun e => e.1 == other) := by
  induction xs with
  | nil =>
    rfl
  | cons x rest ih =>
    obtain ⟨p, slot⟩ := x
    by_cases hp : p = path
    · rw [hp, dropPath_cons_eq, List.find?]
      have hbeq : (path == other) = false := beq_eq_false_iff_ne.mpr (Ne.symm hne)
      simp [hbeq, ih]
    · rw [dropPath_cons_ne path p slot rest hp, List.find?, List.find?]
      simp [ih]

theorem lookup_put_same (st : CliState) (path : String) (slot : StoreSlot) :
    lookupStore (putStore st path slot) path = slot := by
  simp [lookupStore, putStore]

theorem lookup_put_other (st : CliState) (path other : String) (slot : StoreSlot)
    (hne : other ≠ path) :
    lookupStore (putStore st path slot) other = lookupStore st other := by
  have hpo : (path == other) = false := beq_eq_false_iff_ne.mpr (Ne.symm hne)
  have hdrop := dropPath_find_other path other hne st.stores
  simp [lookupStore, putStore, hpo, hdrop]

theorem isAppendOnly_refl (s : GraphState) : IsAppendOnly s s :=
  ⟨⟨[], rfl⟩, ⟨[], rfl⟩, ⟨[], rfl⟩, ⟨[], rfl⟩, ⟨[], rfl⟩⟩

theorem slotAppendOnly_refl (slot : StoreSlot) : slotAppendOnly slot slot := by
  cases slot with
  | missing =>
    rfl
  | corrupt msg =>
    rfl
  | valid s =>
    exact isAppendOnly_refl s

theorem parseCommand_names (space action : String) (rest : List String) (cmd : CliCmd)
    (h : parseCommand space action rest = some cmd) :
    cmd.spaceName = space ∧ cmd.actionName = action := by
  unfold parseCommand at h
  cases hp : parsedFor space action (takePositionals rest).1 (takePositionals rest).2 with
  | none =>
    rw [hp] at h
    cases h
  | some cmd' =>
    rw [hp] at h
    simp at h
    rcases h with ⟨⟨hs, ha⟩, rfl⟩
    exact ⟨hs, ha⟩

theorem parseArgs_help (argv : List String) :
    parseArgs argv = .ok (.help .root) ↔ argv = ["--help"] := by
  constructor
  · intro h
    unfold parseArgs at h
    cases hh : parseHelp argv with
    | none =>
      simp [hh] at h
      split at h <;> try cases h
      · split at h <;> cases h
      · split at h <;> cases h
    | some topic =>
      simp [hh] at h
      cases topic with
      | root =>
        unfold parseHelp at hh
        split at hh
        · rfl
        · cases hh
        · split at hh <;> cases hh
        · split at hh <;> cases hh
        · cases hh
      | space s =>
        cases h
      | leaf s a =>
        cases h
  · intro h
    subst h
    rfl

theorem parseArgs_version (argv : List String) :
    parseArgs argv = .ok .version ↔ argv = ["--version"] := by
  constructor
  · intro h
    unfold parseArgs at h
    cases hh : parseHelp argv with
    | some topic =>
      simp [hh] at h
    | none =>
      simp [hh] at h
      split at h
      · rfl
      · split at h <;> cases h
      · split at h <;> cases h
      · cases h
  · intro h
    subst h
    rfl

theorem parse_requires_space_then_action (argv : List String) (p : Parsed)
    (h : parseArgs argv = .ok p) :
    match p with
    | .help topic => parseHelp argv = some topic
    | .version => argv = ["--version"]
    | .command cmd =>
      (∃ rest, argv = cmd.spaceName :: cmd.actionName :: rest) ∨
        (∃ u rest, cmd = .storeInit u ∧ argv = "init" :: rest) := by
  cases p with
  | help topic =>
    dsimp
    unfold parseArgs at h
    cases hh : parseHelp argv with
    | none =>
      simp [hh] at h
      split at h <;> try cases h
      · split at h <;> cases h
      · split at h <;> cases h
    | some topic' =>
      simp [hh] at h
      cases h
      simp
  | version =>
    exact (parseArgs_version argv).mp h
  | command cmd =>
    cases hh : parseHelp argv with
    | some topic =>
      unfold parseArgs at h
      simp [hh] at h
    | none =>
      cases argv with
      | nil =>
        simp [parseArgs, parseHelp] at h
      | cons space tail =>
        by_cases hi : space = "init"
        · subst hi
          have hparse :
              parseArgs ("init" :: tail) =
                match parseHelp ("init" :: tail) with
                | some topic => .ok (.help topic)
                | none =>
                  match parseStore "init" (takePositionals tail).1 (takePositionals tail).2 with
                  | some cmd => .ok (.command cmd)
                  | none => .error .usageError := by
            simp [parseArgs]
          rw [hparse, hh] at h
          cases hp : parseStore "init" (takePositionals tail).1 (takePositionals tail).2 with
          | none =>
            simp [hp] at h
          | some cmd' =>
            simp [hp] at h
            cases h
            have hinit : ∃ u, cmd = .storeInit u := by
              unfold parseStore at hp
              cases hf : parseFlagList (takePositionals tail).2 emptyRaw with
              | none =>
                simp [hf] at hp
              | some raw =>
                simp [hf] at hp
                by_cases hn : noCommandFlags raw = true
                · simp [hn] at hp
                  cases hpos : (takePositionals tail).1 with
                  | nil =>
                    simp [hpos] at hp
                    exact ⟨utilityOf raw, hp.symm⟩
                  | cons _ _ =>
                    simp [hpos] at hp
                · simp [hn] at hp
            rcases hinit with ⟨u, hu⟩
            exact Or.inr ⟨u, tail, hu, rfl⟩
        · cases tail with
          | nil =>
            by_cases hv : space = "--version"
            · subst hv
              simp [parseArgs, hh] at h
            · simp [parseArgs, hh, hi, hv] at h
          | cons action rest =>
            have hparse :
                parseArgs (space :: action :: rest) =
                  match parseHelp (space :: action :: rest) with
                  | some topic => .ok (.help topic)
                  | none =>
                    match parseCommand space action rest with
                    | some cmd => .ok (.command cmd)
                    | none => .error .usageError := by
              simp [parseArgs]
            rw [hparse, hh] at h
            cases hc : parseCommand space action rest with
            | none =>
              simp [hc] at h
            | some cmd' =>
              simp [hc] at h
              cases h
              have hs := parseCommand_names space action rest cmd hc
              exact Or.inl ⟨rest, by simp [hs.1, hs.2]⟩

theorem okOut_contract (s : String) : StreamOk (okOut s) := by
  simp [StreamOk, okOut, terminate]

theorem errOut_contract (fmt : OutputFormat) (c : ExitCode) (s : String) (h : c ≠ .ok) :
    StreamOk (errOut fmt c s) := by
  constructor
  · simp [errOut, h]
  · intro _
    simp [errOut]

theorem storeError_exit_bijection : StoreErrorExitBijection := by
  refine ⟨?_, ?_, ?_⟩
  · intro e
    cases e <;> simp [exitOfStoreError, ExitCode.toNat]
  · intro c h
    cases c <;> simp [ExitCode.toNat] at h
    · exact ⟨.notFound "", rfl⟩
    · exact ⟨.claimConflict "", rfl⟩
    · exact ⟨.invariantViolation "", rfl⟩
    · exact ⟨.storage "", rfl⟩
  · intro e1 e2 h
    cases e1 <;> cases e2 <;> simp [exitOfStoreError] at h ⊢

theorem wellFormed_put_valid (st : CliState) (path : String) (s : GraphState)
    (hwf : CliWellFormed st) (hs : WellFormed s) :
    CliWellFormed (putStore st path (.valid s)) := by
  intro other s' hlook
  by_cases heq : other = path
  · rw [heq] at hlook
    have := lookup_put_same st path (.valid s)
    rw [this] at hlook
    cases hlook
    exact hs
  · have := lookup_put_other st path other (.valid s) heq
    rw [this] at hlook
    exact hwf other s' hlook

theorem execWrite_path_isolation (st : CliState) (target : String) (s : GraphState)
    (now : Timestamp) (fresh : ClaimId) (cmd : CliCmd) (path : String)
    (hne : path ≠ target) :
    lookupStore (execWrite st target s now fresh cmd).1 path = lookupStore st path := by
  unfold execWrite
  cases cmd with
  | claimAcquire nid holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simp [hexp]
    | some expiresAt =>
      cases hsstep : step s now (.acquireClaim nid holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simp [hexp, CliCmd.writeOp, hsstep]
      | ok pair =>
        cases pair with
        | mk eid s' =>
          simp [hexp, CliCmd.writeOp, hsstep]
          exact lookup_put_other st target path _ hne
  | claimTransfer old holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simp [hexp]
    | some expiresAt =>
      cases hsstep : step s now (.transferClaim old holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simp [hexp, CliCmd.writeOp, hsstep]
      | ok pair =>
        cases pair with
        | mk eid s' =>
          simp [hexp, CliCmd.writeOp, hsstep]
          exact lookup_put_other st target path _ hne
  | vocabAdd k u =>
    cases hsstep : step s now (.addKind k) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      cases pair; simp [CliCmd.writeOp, hsstep]; exact lookup_put_other st target path _ hne
  | vocabRetire k u =>
    cases hsstep : step s now (.retireKind k) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      cases pair; simp [CliCmd.writeOp, hsstep]; exact lookup_put_other st target path _ hne
  | nodeRecord nid k val u =>
    cases hsstep : step s now (.recordNode nid k val) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      cases pair; simp [CliCmd.writeOp, hsstep]; exact lookup_put_other st target path _ hne
  | nodeRetire nid u =>
    cases hsstep : step s now (.recordNode nid kRetired none) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      cases pair; simp [CliCmd.writeOp, hsstep]; exact lookup_put_other st target path _ hne
  | edgeRecord eid src dst k u =>
    cases hsstep : step s now (.recordEdge eid src dst k) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      cases pair; simp [CliCmd.writeOp, hsstep]; exact lookup_put_other st target path _ hne
  | edgeRetire eid src dst u =>
    cases hsstep : step s now (.recordEdge eid src dst kRetired) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      cases pair; simp [CliCmd.writeOp, hsstep]; exact lookup_put_other st target path _ hne
  | claimRetire cid u =>
    cases hsstep : step s now (.retireClaim cid) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      cases pair; simp [CliCmd.writeOp, hsstep]; exact lookup_put_other st target path _ hne
  | storeInit u =>
    simp [CliCmd.writeOp]
  | storeClock u =>
    simp [CliCmd.writeOp]
  | vocabList u =>
    simp [CliCmd.writeOp]
  | nodeGet nid u =>
    simp [CliCmd.writeOp]
  | nodeList a n l u =>
    simp [CliCmd.writeOp]
  | nodeUnclaimed a n l u =>
    simp [CliCmd.writeOp]
  | nodeHistory nid u =>
    simp [CliCmd.writeOp]
  | edgeGet eid u =>
    simp [CliCmd.writeOp]
  | edgeList d u =>
    simp [CliCmd.writeOp]
  | claimList u =>
    simp [CliCmd.writeOp]
  | claimGet nid u =>
    simp [CliCmd.writeOp]
  | claimHistory nid u =>
    simp [CliCmd.writeOp]
  | eventList a l u =>
    simp [CliCmd.writeOp]

theorem execWrite_error_state (st : CliState) (path : String) (s : GraphState)
    (now : Timestamp) (fresh : ClaimId) (cmd : CliCmd)
    (h : (execWrite st path s now fresh cmd).2.exitCode ≠ .ok) :
    (execWrite st path s now fresh cmd).1 = st := by
  unfold execWrite
  cases cmd with
  | claimAcquire nid holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simp [hexp]
    | some expiresAt =>
      cases hsstep : step s now (.acquireClaim nid holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simp [hexp, CliCmd.writeOp, hsstep]
      | ok pair =>
        simp [execWrite, hexp, CliCmd.writeOp, hsstep, okOut] at h
  | claimTransfer old holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simp [hexp]
    | some expiresAt =>
      cases hsstep : step s now (.transferClaim old holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simp [hexp, CliCmd.writeOp, hsstep]
      | ok pair =>
        simp [execWrite, hexp, CliCmd.writeOp, hsstep, okOut] at h
  | vocabAdd k u =>
    cases hsstep : step s now (.addKind k) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      simp [execWrite, CliCmd.writeOp, hsstep, okOut] at h
  | vocabRetire k u =>
    cases hsstep : step s now (.retireKind k) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      simp [execWrite, CliCmd.writeOp, hsstep, okOut] at h
  | nodeRecord nid k val u =>
    cases hsstep : step s now (.recordNode nid k val) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      simp [execWrite, CliCmd.writeOp, hsstep, okOut] at h
  | nodeRetire nid u =>
    cases hsstep : step s now (.recordNode nid kRetired none) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      simp [execWrite, CliCmd.writeOp, hsstep, okOut] at h
  | edgeRecord eid src dst k u =>
    cases hsstep : step s now (.recordEdge eid src dst k) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      simp [execWrite, CliCmd.writeOp, hsstep, okOut] at h
  | edgeRetire eid src dst u =>
    cases hsstep : step s now (.recordEdge eid src dst kRetired) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      simp [execWrite, CliCmd.writeOp, hsstep, okOut] at h
  | claimRetire cid u =>
    cases hsstep : step s now (.retireClaim cid) with
    | error e =>
      simp [CliCmd.writeOp, hsstep]
    | ok pair =>
      simp [execWrite, CliCmd.writeOp, hsstep, okOut] at h
  | storeInit u =>
    simp [CliCmd.writeOp]
  | storeClock u =>
    simp [CliCmd.writeOp]
  | vocabList u =>
    simp [CliCmd.writeOp]
  | nodeGet nid u =>
    simp [CliCmd.writeOp]
  | nodeList a n l u =>
    simp [CliCmd.writeOp]
  | nodeUnclaimed a n l u =>
    simp [CliCmd.writeOp]
  | nodeHistory nid u =>
    simp [CliCmd.writeOp]
  | edgeGet eid u =>
    simp [CliCmd.writeOp]
  | edgeList d u =>
    simp [CliCmd.writeOp]
  | claimList u =>
    simp [CliCmd.writeOp]
  | claimGet nid u =>
    simp [CliCmd.writeOp]
  | claimHistory nid u =>
    simp [CliCmd.writeOp]
  | eventList a l u =>
    simp [CliCmd.writeOp]

theorem runCommand_error_state (st : CliState) (env : CliEnv) (cmd : CliCmd)
    (h : (runCommand st env cmd).2.exitCode ≠ .ok) :
    (runCommand st env cmd).1 = st := by
  cases cmd with
  | storeInit u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, okOut] at h
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, okOut] at h
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
  | storeClock u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | vocabList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | nodeGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | nodeList a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | nodeUnclaimed a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | nodeHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | edgeGet eid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | edgeList d u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | claimList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | claimGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | claimHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | eventList a l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, okOut, errOut] at h ⊢
  | vocabAdd k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead] at h ⊢
      exact execWrite_error_state st _ s _ env.freshUuid _ h
  | vocabRetire k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead] at h ⊢
      exact execWrite_error_state st _ s _ env.freshUuid _ h
  | nodeRecord nid k val u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead] at h ⊢
      exact execWrite_error_state st _ s _ env.freshUuid _ h
  | nodeRetire nid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead] at h ⊢
      exact execWrite_error_state st _ s _ env.freshUuid _ h
  | edgeRecord eid src dst k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead] at h ⊢
      exact execWrite_error_state st _ s _ env.freshUuid _ h
  | edgeRetire eid src dst u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead] at h ⊢
      exact execWrite_error_state st _ s _ env.freshUuid _ h
  | claimAcquire nid holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead] at h ⊢
      exact execWrite_error_state st _ s _ env.freshUuid _ h
  | claimRetire cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead] at h ⊢
      exact execWrite_error_state st _ s _ env.freshUuid _ h
  | claimTransfer old holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead] at h ⊢
      exact execWrite_error_state st _ s _ env.freshUuid _ h

theorem cli_error_preserves_state (st : CliState) (env : CliEnv)
    (h : (stepCli st env).2.exitCode ≠ .ok) :
    (stepCli st env).1 = st := by
  unfold stepCli
  cases hp : parseArgs env.argv with
  | error c =>
    simp []
  | ok p =>
    cases p with
    | help _ =>
      simp [stepCli, hp, okOut] at h
    | version =>
      simp [stepCli, hp, okOut] at h
    | command cmd =>
      simp
      exact runCommand_error_state st env cmd (by simpa [stepCli, hp] using h)

theorem runCommand_read_state (st : CliState) (env : CliEnv) (cmd : CliCmd)
    (hread : cmd.isRead = true) :
    (runCommand st env cmd).1 = st := by
  cases cmd with
  | storeInit u =>
    simp [CliCmd.isRead] at hread
  | vocabAdd k u =>
    simp [CliCmd.isRead] at hread
  | vocabRetire k u =>
    simp [CliCmd.isRead] at hread
  | nodeRecord nid k val u =>
    simp [CliCmd.isRead] at hread
  | nodeRetire nid u =>
    simp [CliCmd.isRead] at hread
  | edgeRecord eid src dst k u =>
    simp [CliCmd.isRead] at hread
  | edgeRetire eid src dst u =>
    simp [CliCmd.isRead] at hread
  | claimAcquire nid holder exp cid u =>
    simp [CliCmd.isRead] at hread
  | claimRetire cid u =>
    simp [CliCmd.isRead] at hread
  | claimTransfer old holder exp cid u =>
    simp [CliCmd.isRead] at hread
  | storeClock u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | vocabList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | nodeGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | nodeList a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | nodeUnclaimed a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | nodeHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | edgeGet eid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | edgeList d u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | claimList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | claimGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | claimHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | eventList a l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]

theorem cli_read_preserves_state (st : CliState) (env : CliEnv) (cmd : CliCmd)
    (hparse : parseArgs env.argv = .ok (.command cmd)) (hread : cmd.isRead = true) :
    (stepCli st env).1 = st := by
  simp [stepCli, hparse]
  exact runCommand_read_state st env cmd hread

theorem runCommand_path_isolation (st : CliState) (env : CliEnv) (cmd : CliCmd) (path : String)
    (hne : resolveTarget env cmd.utility ≠ path) :
    lookupStore (runCommand st env cmd).1 path = lookupStore st path := by
  cases cmd with
  | storeInit u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility]
      exact lookup_put_other st _ path _ (Ne.symm hne)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
  | storeClock u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | vocabList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | nodeGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | nodeList a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | nodeUnclaimed a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | nodeHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | edgeGet eid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | edgeList d u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | claimList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | claimGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | claimHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | eventList a l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
  | vocabAdd k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_path_isolation st _ s _ env.freshUuid _ path (Ne.symm hne)
  | vocabRetire k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_path_isolation st _ s _ env.freshUuid _ path (Ne.symm hne)
  | nodeRecord nid k val u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_path_isolation st _ s _ env.freshUuid _ path (Ne.symm hne)
  | nodeRetire nid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_path_isolation st _ s _ env.freshUuid _ path (Ne.symm hne)
  | edgeRecord eid src dst k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_path_isolation st _ s _ env.freshUuid _ path (Ne.symm hne)
  | edgeRetire eid src dst u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_path_isolation st _ s _ env.freshUuid _ path (Ne.symm hne)
  | claimAcquire nid holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_path_isolation st _ s _ env.freshUuid _ path (Ne.symm hne)
  | claimRetire cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_path_isolation st _ s _ env.freshUuid _ path (Ne.symm hne)
  | claimTransfer old holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_path_isolation st _ s _ env.freshUuid _ path (Ne.symm hne)

theorem cli_path_isolation (st : CliState) (env : CliEnv) (path : String)
    (hpath : commandPath env ≠ some path) :
    lookupStore (stepCli st env).1 path = lookupStore st path := by
  unfold stepCli
  cases hp : parseArgs env.argv with
  | error c =>
    simp []
  | ok p =>
    cases p with
    | help _ =>
      simp []
    | version =>
      simp []
    | command cmd =>
      simp []
      have hne : resolveTarget env cmd.utility ≠ path := by
        intro heq
        apply hpath
        simp [commandPath, hp, heq]
      exact runCommand_path_isolation st env cmd path hne

theorem execWrite_preserves_wf (st : CliState) (path : String) (s : GraphState)
    (now : Timestamp) (fresh : ClaimId) (cmd : CliCmd)
    (hwf : CliWellFormed st) (hs : WellFormed s) :
    CliWellFormed (execWrite st path s now fresh cmd).1 := by
  unfold execWrite
  cases cmd with
  | claimAcquire nid holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simpa [hexp] using hwf
    | some expiresAt =>
      cases hsstep : step s now (.acquireClaim nid holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simpa [hexp, CliCmd.writeOp, hsstep] using hwf
      | ok pair =>
        cases pair with
        | mk eid s' =>
          simp [hexp, CliCmd.writeOp, hsstep]
          exact wellFormed_put_valid st path s' hwf
            (step_preserves_wellFormed s s' now _ eid hs hsstep)
  | claimTransfer old holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simpa [hexp] using hwf
    | some expiresAt =>
      cases hsstep : step s now (.transferClaim old holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simpa [hexp, CliCmd.writeOp, hsstep] using hwf
      | ok pair =>
        cases pair with
        | mk eid s' =>
          simp [hexp, CliCmd.writeOp, hsstep]
          exact wellFormed_put_valid st path s' hwf
            (step_preserves_wellFormed s s' now _ eid hs hsstep)
  | vocabAdd k u =>
    cases hsstep : step s now (.addKind k) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hwf
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep]
        exact wellFormed_put_valid st path s' hwf
          (step_preserves_wellFormed s s' now _ eid hs hsstep)
  | vocabRetire k u =>
    cases hsstep : step s now (.retireKind k) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hwf
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep]
        exact wellFormed_put_valid st path s' hwf
          (step_preserves_wellFormed s s' now _ eid hs hsstep)
  | nodeRecord nid k val u =>
    cases hsstep : step s now (.recordNode nid k val) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hwf
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep]
        exact wellFormed_put_valid st path s' hwf
          (step_preserves_wellFormed s s' now _ eid hs hsstep)
  | nodeRetire nid u =>
    cases hsstep : step s now (.recordNode nid kRetired none) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hwf
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep]
        exact wellFormed_put_valid st path s' hwf
          (step_preserves_wellFormed s s' now _ eid hs hsstep)
  | edgeRecord eid src dst k u =>
    cases hsstep : step s now (.recordEdge eid src dst k) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hwf
    | ok pair =>
      cases pair with
      | mk eid' s' =>
        simp [CliCmd.writeOp, hsstep]
        exact wellFormed_put_valid st path s' hwf
          (step_preserves_wellFormed s s' now _ eid' hs hsstep)
  | edgeRetire eid src dst u =>
    cases hsstep : step s now (.recordEdge eid src dst kRetired) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hwf
    | ok pair =>
      cases pair with
      | mk eid' s' =>
        simp [CliCmd.writeOp, hsstep]
        exact wellFormed_put_valid st path s' hwf
          (step_preserves_wellFormed s s' now _ eid' hs hsstep)
  | claimRetire cid u =>
    cases hsstep : step s now (.retireClaim cid) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hwf
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep]
        exact wellFormed_put_valid st path s' hwf
          (step_preserves_wellFormed s s' now _ eid hs hsstep)
  | storeInit u =>
    simpa [CliCmd.writeOp] using hwf
  | storeClock u =>
    simpa [CliCmd.writeOp] using hwf
  | vocabList u =>
    simpa [CliCmd.writeOp] using hwf
  | nodeGet nid u =>
    simpa [CliCmd.writeOp] using hwf
  | nodeList a n l u =>
    simpa [CliCmd.writeOp] using hwf
  | nodeUnclaimed a n l u =>
    simpa [CliCmd.writeOp] using hwf
  | nodeHistory nid u =>
    simpa [CliCmd.writeOp] using hwf
  | edgeGet eid u =>
    simpa [CliCmd.writeOp] using hwf
  | edgeList d u =>
    simpa [CliCmd.writeOp] using hwf
  | claimList u =>
    simpa [CliCmd.writeOp] using hwf
  | claimGet nid u =>
    simpa [CliCmd.writeOp] using hwf
  | claimHistory nid u =>
    simpa [CliCmd.writeOp] using hwf
  | eventList a l u =>
    simpa [CliCmd.writeOp] using hwf

theorem runCommand_preserves_wf (st : CliState) (env : CliEnv) (cmd : CliCmd)
    (hwf : CliWellFormed st) :
    CliWellFormed (runCommand st env cmd).1 := by
  unfold runCommand
  cases cmd with
  | storeInit u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, execCmd, CliCmd.utility]
      exact wellFormed_put_valid st _ _ hwf (init_wellFormed _)
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.utility]
      exact hwf
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
  | storeClock u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | vocabList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | nodeGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | nodeList a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | nodeUnclaimed a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | nodeHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | edgeGet eid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | edgeList d u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | claimList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | claimGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | claimHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | eventList a l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hwf
  | vocabAdd k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_wf st _ s _ env.freshUuid _ hwf (hwf _ _ hlook)
  | vocabRetire k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_wf st _ s _ env.freshUuid _ hwf (hwf _ _ hlook)
  | nodeRecord nid k val u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_wf st _ s _ env.freshUuid _ hwf (hwf _ _ hlook)
  | nodeRetire nid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_wf st _ s _ env.freshUuid _ hwf (hwf _ _ hlook)
  | edgeRecord eid src dst k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_wf st _ s _ env.freshUuid _ hwf (hwf _ _ hlook)
  | edgeRetire eid src dst u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_wf st _ s _ env.freshUuid _ hwf (hwf _ _ hlook)
  | claimAcquire nid holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_wf st _ s _ env.freshUuid _ hwf (hwf _ _ hlook)
  | claimRetire cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_wf st _ s _ env.freshUuid _ hwf (hwf _ _ hlook)
  | claimTransfer old holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hwf
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_wf st _ s _ env.freshUuid _ hwf (hwf _ _ hlook)

theorem reachable_put_valid (st : CliState) (path : String) (s : GraphState)
    (hr : CliReachable st) (hs : Reachable s) :
    CliReachable (putStore st path (.valid s)) := by
  intro other s' hlook
  by_cases heq : other = path
  · rw [heq] at hlook
    have := lookup_put_same st path (.valid s)
    rw [this] at hlook
    cases hlook
    exact hs
  · have := lookup_put_other st path other (.valid s) heq
    rw [this] at hlook
    exact hr other s' hlook

theorem execWrite_preserves_reachable (st : CliState) (path : String) (s : GraphState)
    (now : Timestamp) (fresh : ClaimId) (cmd : CliCmd)
    (hr : CliReachable st) (hs : Reachable s) :
    CliReachable (execWrite st path s now fresh cmd).1 := by
  unfold execWrite
  cases cmd with
  | claimAcquire nid holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simpa [hexp] using hr
    | some expiresAt =>
      cases hsstep : step s now (.acquireClaim nid holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simpa [hexp, CliCmd.writeOp, hsstep] using hr
      | ok pair =>
        cases pair with
        | mk eid s' =>
          simp [hexp, CliCmd.writeOp, hsstep]
          exact reachable_put_valid st path s' hr
            (Reachable.step s s' now _ eid hs hsstep)
  | claimTransfer old holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simpa [hexp] using hr
    | some expiresAt =>
      cases hsstep : step s now (.transferClaim old holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simpa [hexp, CliCmd.writeOp, hsstep] using hr
      | ok pair =>
        cases pair with
        | mk eid s' =>
          simp [hexp, CliCmd.writeOp, hsstep]
          exact reachable_put_valid st path s' hr
            (Reachable.step s s' now _ eid hs hsstep)
  | vocabAdd k u =>
    cases hsstep : step s now (.addKind k) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hr
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep]
        exact reachable_put_valid st path s' hr
          (Reachable.step s s' now _ eid hs hsstep)
  | vocabRetire k u =>
    cases hsstep : step s now (.retireKind k) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hr
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep]
        exact reachable_put_valid st path s' hr
          (Reachable.step s s' now _ eid hs hsstep)
  | nodeRecord nid k val u =>
    cases hsstep : step s now (.recordNode nid k val) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hr
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep]
        exact reachable_put_valid st path s' hr
          (Reachable.step s s' now _ eid hs hsstep)
  | nodeRetire nid u =>
    cases hsstep : step s now (.recordNode nid kRetired none) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hr
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep]
        exact reachable_put_valid st path s' hr
          (Reachable.step s s' now _ eid hs hsstep)
  | edgeRecord eid src dst k u =>
    cases hsstep : step s now (.recordEdge eid src dst k) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hr
    | ok pair =>
      cases pair with
      | mk eid' s' =>
        simp [CliCmd.writeOp, hsstep]
        exact reachable_put_valid st path s' hr
          (Reachable.step s s' now _ eid' hs hsstep)
  | edgeRetire eid src dst u =>
    cases hsstep : step s now (.recordEdge eid src dst kRetired) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hr
    | ok pair =>
      cases pair with
      | mk eid' s' =>
        simp [CliCmd.writeOp, hsstep]
        exact reachable_put_valid st path s' hr
          (Reachable.step s s' now _ eid' hs hsstep)
  | claimRetire cid u =>
    cases hsstep : step s now (.retireClaim cid) with
    | error e =>
      simpa [CliCmd.writeOp, hsstep] using hr
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep]
        exact reachable_put_valid st path s' hr
          (Reachable.step s s' now _ eid hs hsstep)
  | storeInit u =>
    simpa [CliCmd.writeOp] using hr
  | storeClock u =>
    simpa [CliCmd.writeOp] using hr
  | vocabList u =>
    simpa [CliCmd.writeOp] using hr
  | nodeGet nid u =>
    simpa [CliCmd.writeOp] using hr
  | nodeList a n l u =>
    simpa [CliCmd.writeOp] using hr
  | nodeUnclaimed a n l u =>
    simpa [CliCmd.writeOp] using hr
  | nodeHistory nid u =>
    simpa [CliCmd.writeOp] using hr
  | edgeGet eid u =>
    simpa [CliCmd.writeOp] using hr
  | edgeList d u =>
    simpa [CliCmd.writeOp] using hr
  | claimList u =>
    simpa [CliCmd.writeOp] using hr
  | claimGet nid u =>
    simpa [CliCmd.writeOp] using hr
  | claimHistory nid u =>
    simpa [CliCmd.writeOp] using hr
  | eventList a l u =>
    simpa [CliCmd.writeOp] using hr

theorem runCommand_preserves_reachable (st : CliState) (env : CliEnv) (cmd : CliCmd)
    (hr : CliReachable st) :
    CliReachable (runCommand st env cmd).1 := by
  unfold runCommand
  cases cmd with
  | storeInit u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, execCmd, CliCmd.utility]
      exact reachable_put_valid st _ _ hr (Reachable.init _)
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.utility]
      exact hr
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
  | storeClock u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | vocabList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | nodeGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | nodeList a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | nodeUnclaimed a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | nodeHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | edgeGet eid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | edgeList d u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | claimList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | claimGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | claimHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | eventList a l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;> simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility] <;> exact hr
  | vocabAdd k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_reachable st _ s _ env.freshUuid _ hr (hr _ _ hlook)
  | vocabRetire k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_reachable st _ s _ env.freshUuid _ hr (hr _ _ hlook)
  | nodeRecord nid k val u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_reachable st _ s _ env.freshUuid _ hr (hr _ _ hlook)
  | nodeRetire nid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_reachable st _ s _ env.freshUuid _ hr (hr _ _ hlook)
  | edgeRecord eid src dst k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_reachable st _ s _ env.freshUuid _ hr (hr _ _ hlook)
  | edgeRetire eid src dst u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_reachable st _ s _ env.freshUuid _ hr (hr _ _ hlook)
  | claimAcquire nid holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_reachable st _ s _ env.freshUuid _ hr (hr _ _ hlook)
  | claimRetire cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_reachable st _ s _ env.freshUuid _ hr (hr _ _ hlook)
  | claimTransfer old holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | corrupt msg =>
      simp [openStore, hlook, CliCmd.utility]
      exact hr
    | valid s =>
      simp [openStore, hlook, execCmd, CliCmd.isRead, CliCmd.utility]
      exact execWrite_preserves_reachable st _ s _ env.freshUuid _ hr (hr _ _ hlook)

theorem cli_preserves_wellFormed (st : CliState) (env : CliEnv) (hwf : CliWellFormed st) :
    CliWellFormed (stepCli st env).1 := by
  unfold stepCli
  cases hp : parseArgs env.argv with
  | error c =>
    simpa [hp] using hwf
  | ok p =>
    cases p with
    | help _ =>
      simpa [hp] using hwf
    | version =>
      simpa [hp] using hwf
    | command cmd =>
      simpa [hp] using runCommand_preserves_wf st env cmd hwf

theorem execWrite_append_only (st : CliState) (path : String) (s : GraphState)
    (now : Timestamp) (fresh : ClaimId) (cmd : CliCmd)
    (hslot : lookupStore st path = .valid s) :
    slotAppendOnly (.valid s) (lookupStore (execWrite st path s now fresh cmd).1 path) := by
  unfold execWrite
  cases cmd with
  | claimAcquire nid holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simp [hexp, hslot, slotAppendOnly]
      exact isAppendOnly_refl s
    | some expiresAt =>
      cases hsstep : step s now (.acquireClaim nid holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simp [hexp, CliCmd.writeOp, hsstep, hslot, slotAppendOnly]
        exact isAppendOnly_refl s
      | ok pair =>
        cases pair with
        | mk eid s' =>
          simp [hexp, CliCmd.writeOp, hsstep, lookup_put_same, slotAppendOnly]
          exact step_is_append_only s s' now _ eid hsstep
  | claimTransfer old holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simp [hexp, hslot, slotAppendOnly]
      exact isAppendOnly_refl s
    | some expiresAt =>
      cases hsstep : step s now (.transferClaim old holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simp [hexp, CliCmd.writeOp, hsstep, hslot, slotAppendOnly]
        exact isAppendOnly_refl s
      | ok pair =>
        cases pair with
        | mk eid s' =>
          simp [hexp, CliCmd.writeOp, hsstep, lookup_put_same, slotAppendOnly]
          exact step_is_append_only s s' now _ eid hsstep
  | vocabAdd k u =>
    cases hsstep : step s now (.addKind k) with
    | error e =>
      simp [CliCmd.writeOp, hsstep, hslot, slotAppendOnly]
      exact isAppendOnly_refl s
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep, lookup_put_same, slotAppendOnly]
        exact step_is_append_only s s' now _ eid hsstep
  | vocabRetire k u =>
    cases hsstep : step s now (.retireKind k) with
    | error e =>
      simp [CliCmd.writeOp, hsstep, hslot, slotAppendOnly]
      exact isAppendOnly_refl s
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep, lookup_put_same, slotAppendOnly]
        exact step_is_append_only s s' now _ eid hsstep
  | nodeRecord nid k val u =>
    cases hsstep : step s now (.recordNode nid k val) with
    | error e =>
      simp [CliCmd.writeOp, hsstep, hslot, slotAppendOnly]
      exact isAppendOnly_refl s
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep, lookup_put_same, slotAppendOnly]
        exact step_is_append_only s s' now _ eid hsstep
  | nodeRetire nid u =>
    cases hsstep : step s now (.recordNode nid kRetired none) with
    | error e =>
      simp [CliCmd.writeOp, hsstep, hslot, slotAppendOnly]
      exact isAppendOnly_refl s
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep, lookup_put_same, slotAppendOnly]
        exact step_is_append_only s s' now _ eid hsstep
  | edgeRecord eid src dst k u =>
    cases hsstep : step s now (.recordEdge eid src dst k) with
    | error e =>
      simp [CliCmd.writeOp, hsstep, hslot, slotAppendOnly]
      exact isAppendOnly_refl s
    | ok pair =>
      cases pair with
      | mk eid' s' =>
        simp [CliCmd.writeOp, hsstep, lookup_put_same, slotAppendOnly]
        exact step_is_append_only s s' now _ eid' hsstep
  | edgeRetire eid src dst u =>
    cases hsstep : step s now (.recordEdge eid src dst kRetired) with
    | error e =>
      simp [CliCmd.writeOp, hsstep, hslot, slotAppendOnly]
      exact isAppendOnly_refl s
    | ok pair =>
      cases pair with
      | mk eid' s' =>
        simp [CliCmd.writeOp, hsstep, lookup_put_same, slotAppendOnly]
        exact step_is_append_only s s' now _ eid' hsstep
  | claimRetire cid u =>
    cases hsstep : step s now (.retireClaim cid) with
    | error e =>
      simp [CliCmd.writeOp, hsstep, hslot, slotAppendOnly]
      exact isAppendOnly_refl s
    | ok pair =>
      cases pair with
      | mk eid s' =>
        simp [CliCmd.writeOp, hsstep, lookup_put_same, slotAppendOnly]
        exact step_is_append_only s s' now _ eid hsstep
  | storeInit u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | storeClock u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | vocabList u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | nodeGet nid u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | nodeList a n l u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | nodeUnclaimed a n l u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | nodeHistory nid u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | edgeGet eid u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | edgeList d u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | claimList u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | claimGet nid u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | claimHistory nid u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s
  | eventList a l u =>
    simp [CliCmd.writeOp, hslot, slotAppendOnly]
    exact isAppendOnly_refl s

theorem runCommand_append_only (st : CliState) (env : CliEnv) (cmd : CliCmd) :
    slotAppendOnly (lookupStore st (resolveTarget env cmd.utility))
      (lookupStore (runCommand st env cmd).1 (resolveTarget env cmd.utility)) := by
  cases cmd with
  | storeInit u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, lookup_put_same, slotAppendOnly]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, slotAppendOnly]
      exact isAppendOnly_refl s
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
  | storeClock u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | vocabList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | nodeGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | nodeList a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | nodeUnclaimed a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | nodeHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | edgeGet eid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | edgeList d u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | claimList u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | claimGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | claimHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | eventList a l u =>
    cases hlook : lookupStore st (resolveTarget env u) <;>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead, slotAppendOnly] <;>
      first | exact isAppendOnly_refl _ | rfl
  | vocabAdd k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_append_only st _ s _ env.freshUuid _ hlook
  | vocabRetire k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_append_only st _ s _ env.freshUuid _ hlook
  | nodeRecord nid k val u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_append_only st _ s _ env.freshUuid _ hlook
  | nodeRetire nid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_append_only st _ s _ env.freshUuid _ hlook
  | edgeRecord eid src dst k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_append_only st _ s _ env.freshUuid _ hlook
  | edgeRetire eid src dst u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_append_only st _ s _ env.freshUuid _ hlook
  | claimAcquire nid holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_append_only st _ s _ env.freshUuid _ hlook
  | claimRetire cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_append_only st _ s _ env.freshUuid _ hlook
  | claimTransfer old holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility, slotAppendOnly]
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact execWrite_append_only st _ s _ env.freshUuid _ hlook

theorem cli_step_append_only (st : CliState) (env : CliEnv) (path : String) :
    slotAppendOnly (lookupStore st path) (lookupStore (stepCli st env).1 path) := by
  by_cases hpath : commandPath env = some path
  · cases hp : parseArgs env.argv with
    | error c =>
      simp [commandPath, hp] at hpath
    | ok p =>
      cases p with
      | help _ =>
        simp [commandPath, hp] at hpath
      | version =>
        simp [commandPath, hp] at hpath
      | command cmd =>
        simp [commandPath, hp] at hpath
        cases hpath
        simpa [stepCli, hp] using runCommand_append_only st env cmd
  · have := cli_path_isolation st env path hpath
    simpa [this] using slotAppendOnly_refl (lookupStore st path)

theorem cli_preserves_reachable (st : CliState) (env : CliEnv) (hr : CliReachable st) :
    CliReachable (stepCli st env).1 := by
  unfold stepCli
  cases hp : parseArgs env.argv with
  | error c =>
    simpa [hp] using hr
  | ok p =>
    cases p with
    | help _ =>
      simpa [hp] using hr
    | version =>
      simpa [hp] using hr
    | command cmd =>
      simpa [hp] using runCommand_preserves_reachable st env cmd hr

theorem reachable_wellFormed_cli (st : CliState) (hr : CliReachable st) : CliWellFormed st := by
  intro path s hlook
  exact reachable_wellFormed s (hr path s hlook)

theorem execWrite_delegates (st : CliState) (path : String) (s : GraphState)
    (now : Timestamp) (fresh : ClaimId) (cmd : CliCmd)
    (hne : ∀ u, cmd ≠ .storeInit u)
    (hok : (execWrite st path s now fresh cmd).2.exitCode = .ok) :
    ∃ op eid s',
      cmd.writeOp fresh
          (match cmd with
          | .claimAcquire _ _ exp _ _ => (resolveExpiry now exp).getD 0
          | .claimTransfer _ _ exp _ _ => (resolveExpiry now exp).getD 0
          | _ => 0) = some op ∧
        step s now op = .ok (eid, s') ∧
        lookupStore (execWrite st path s now fresh cmd).1 path = .valid s' := by
  cases cmd with
  | storeInit u =>
    exact (hne u rfl).elim
  | storeClock u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | vocabList u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | nodeGet nid u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | nodeList a n l u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | nodeUnclaimed a n l u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | nodeHistory nid u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | edgeGet eid u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | edgeList d u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | claimList u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | claimGet nid u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | claimHistory nid u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | eventList a l u =>
    simp [execWrite, CliCmd.writeOp, errOut] at hok
  | vocabAdd k u =>
    cases hsstep : step s now (.addKind k) with
    | error e =>
      simp [execWrite, CliCmd.writeOp, hsstep, errOut] at hok
      cases e <;> simp [exitOfStoreError] at hok
    | ok pair =>
      cases pair with
      | mk eid s' =>
        refine ⟨.addKind k, eid, s', rfl, hsstep, ?_⟩
        simp [execWrite, CliCmd.writeOp, hsstep, lookup_put_same]
  | vocabRetire k u =>
    cases hsstep : step s now (.retireKind k) with
    | error e =>
      simp [execWrite, CliCmd.writeOp, hsstep, errOut] at hok
      cases e <;> simp [exitOfStoreError] at hok
    | ok pair =>
      cases pair with
      | mk eid s' =>
        refine ⟨.retireKind k, eid, s', rfl, hsstep, ?_⟩
        simp [execWrite, CliCmd.writeOp, hsstep, lookup_put_same]
  | nodeRecord nid k val u =>
    cases hsstep : step s now (.recordNode nid k val) with
    | error e =>
      simp [execWrite, CliCmd.writeOp, hsstep, errOut] at hok
      cases e <;> simp [exitOfStoreError] at hok
    | ok pair =>
      cases pair with
      | mk eid s' =>
        refine ⟨.recordNode nid k val, eid, s', rfl, hsstep, ?_⟩
        simp [execWrite, CliCmd.writeOp, hsstep, lookup_put_same]
  | nodeRetire nid u =>
    cases hsstep : step s now (.recordNode nid kRetired none) with
    | error e =>
      simp [execWrite, CliCmd.writeOp, hsstep, errOut] at hok
      cases e <;> simp [exitOfStoreError] at hok
    | ok pair =>
      cases pair with
      | mk eid s' =>
        refine ⟨.recordNode nid kRetired none, eid, s', rfl, hsstep, ?_⟩
        simp [execWrite, CliCmd.writeOp, hsstep, lookup_put_same]
  | edgeRecord eid src dst k u =>
    cases hsstep : step s now (.recordEdge eid src dst k) with
    | error e =>
      simp [execWrite, CliCmd.writeOp, hsstep, errOut] at hok
      cases e <;> simp [exitOfStoreError] at hok
    | ok pair =>
      cases pair with
      | mk eid' s' =>
        refine ⟨.recordEdge eid src dst k, eid', s', rfl, hsstep, ?_⟩
        simp [execWrite, CliCmd.writeOp, hsstep, lookup_put_same]
  | edgeRetire eid src dst u =>
    cases hsstep : step s now (.recordEdge eid src dst kRetired) with
    | error e =>
      simp [execWrite, CliCmd.writeOp, hsstep, errOut] at hok
      cases e <;> simp [exitOfStoreError] at hok
    | ok pair =>
      cases pair with
      | mk eid' s' =>
        refine ⟨.recordEdge eid src dst kRetired, eid', s', rfl, hsstep, ?_⟩
        simp [execWrite, CliCmd.writeOp, hsstep, lookup_put_same]
  | claimRetire cid u =>
    cases hsstep : step s now (.retireClaim cid) with
    | error e =>
      simp [execWrite, CliCmd.writeOp, hsstep, errOut] at hok
      cases e <;> simp [exitOfStoreError] at hok
    | ok pair =>
      cases pair with
      | mk eid s' =>
        refine ⟨.retireClaim cid, eid, s', rfl, hsstep, ?_⟩
        simp [execWrite, CliCmd.writeOp, hsstep, lookup_put_same]
  | claimAcquire nid holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simp [execWrite, hexp, errOut] at hok
    | some expiresAt =>
      cases hsstep : step s now (.acquireClaim nid holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simp [execWrite, hexp, CliCmd.writeOp, hsstep, errOut] at hok
        cases e <;> simp [exitOfStoreError] at hok
      | ok pair =>
        cases pair with
        | mk eid s' =>
          refine ⟨.acquireClaim nid holder expiresAt (cid.getD (normalizeUuid fresh)), eid, s', ?_, hsstep, ?_⟩
          · simp [CliCmd.writeOp, hexp]
          · simp [execWrite, hexp, CliCmd.writeOp, hsstep, lookup_put_same]
  | claimTransfer old holder exp cid u =>
    cases hexp : resolveExpiry now exp with
    | none =>
      simp [execWrite, hexp, errOut] at hok
    | some expiresAt =>
      cases hsstep : step s now (.transferClaim old holder expiresAt (cid.getD (normalizeUuid fresh))) with
      | error e =>
        simp [execWrite, hexp, CliCmd.writeOp, hsstep, errOut] at hok
        cases e <;> simp [exitOfStoreError] at hok
      | ok pair =>
        cases pair with
        | mk eid s' =>
          refine ⟨.transferClaim old holder expiresAt (cid.getD (normalizeUuid fresh)), eid, s', ?_, hsstep, ?_⟩
          · simp [CliCmd.writeOp, hexp]
          · simp [execWrite, hexp, CliCmd.writeOp, hsstep, lookup_put_same]

theorem runCommand_of_valid_write (st : CliState) (env : CliEnv) (cmd : CliCmd) (s : GraphState)
    (hwrite : cmd.isRead = false) (hne : ∀ u, cmd ≠ .storeInit u)
    (hslot : lookupStore st (resolveTarget env cmd.utility) = .valid s) :
    runCommand st env cmd =
      execWrite st (resolveTarget env cmd.utility) s (resolveNow env cmd.utility)
        env.freshUuid cmd := by
  cases cmd with
  | storeInit u =>
    exact (hne u rfl).elim
  | storeClock u =>
    simp [CliCmd.isRead] at hwrite
  | vocabList u =>
    simp [CliCmd.isRead] at hwrite
  | nodeGet nid u =>
    simp [CliCmd.isRead] at hwrite
  | nodeList a n l u =>
    simp [CliCmd.isRead] at hwrite
  | nodeUnclaimed a n l u =>
    simp [CliCmd.isRead] at hwrite
  | nodeHistory nid u =>
    simp [CliCmd.isRead] at hwrite
  | edgeGet eid u =>
    simp [CliCmd.isRead] at hwrite
  | edgeList d u =>
    simp [CliCmd.isRead] at hwrite
  | claimList u =>
    simp [CliCmd.isRead] at hwrite
  | claimGet nid u =>
    simp [CliCmd.isRead] at hwrite
  | claimHistory nid u =>
    simp [CliCmd.isRead] at hwrite
  | eventList a l u =>
    simp [CliCmd.isRead] at hwrite
  | vocabAdd k u =>
    unfold runCommand
    simp [CliCmd.utility] at hslot
    simp [openStore, hslot, execCmd, CliCmd.isRead, CliCmd.utility]
  | vocabRetire k u =>
    unfold runCommand
    simp [CliCmd.utility] at hslot
    simp [openStore, hslot, execCmd, CliCmd.isRead, CliCmd.utility]
  | nodeRecord nid k val u =>
    unfold runCommand
    simp [CliCmd.utility] at hslot
    simp [openStore, hslot, execCmd, CliCmd.isRead, CliCmd.utility]
  | nodeRetire nid u =>
    unfold runCommand
    simp [CliCmd.utility] at hslot
    simp [openStore, hslot, execCmd, CliCmd.isRead, CliCmd.utility]
  | edgeRecord eid src dst k u =>
    unfold runCommand
    simp [CliCmd.utility] at hslot
    simp [openStore, hslot, execCmd, CliCmd.isRead, CliCmd.utility]
  | edgeRetire eid src dst u =>
    unfold runCommand
    simp [CliCmd.utility] at hslot
    simp [openStore, hslot, execCmd, CliCmd.isRead, CliCmd.utility]
  | claimAcquire nid holder exp cid u =>
    unfold runCommand
    simp [CliCmd.utility] at hslot
    simp [openStore, hslot, execCmd, CliCmd.isRead, CliCmd.utility]
  | claimRetire cid u =>
    unfold runCommand
    simp [CliCmd.utility] at hslot
    simp [openStore, hslot, execCmd, CliCmd.isRead, CliCmd.utility]
  | claimTransfer old holder exp cid u =>
    unfold runCommand
    simp [CliCmd.utility] at hslot
    simp [openStore, hslot, execCmd, CliCmd.isRead, CliCmd.utility]

theorem cli_write_delegates_to_core (st : CliState) (env : CliEnv) (cmd : CliCmd)
    (hparse : parseArgs env.argv = .ok (.command cmd))
    (hwrite : cmd.isRead = false) (hne : ∀ u, cmd ≠ .storeInit u)
    (s : GraphState)
    (hslot : lookupStore st (resolveTarget env cmd.utility) = .valid s)
    (hok : (stepCli st env).2.exitCode = .ok) :
    ∃ op eid s',
      cmd.writeOp env.freshUuid
          (match cmd with
          | .claimAcquire _ _ exp _ _ =>
            (resolveExpiry (resolveNow env cmd.utility) exp).getD 0
          | .claimTransfer _ _ exp _ _ =>
            (resolveExpiry (resolveNow env cmd.utility) exp).getD 0
          | _ => 0) = some op ∧
        step s (resolveNow env cmd.utility) op = .ok (eid, s') ∧
        lookupStore (stepCli st env).1 (resolveTarget env cmd.utility) = .valid s' := by
  have hstepcli : stepCli st env = runCommand st env cmd := by
    simp [stepCli, hparse]
  have hrun : (runCommand st env cmd).2.exitCode = .ok := by
    simpa [hstepcli] using hok
  have heq : runCommand st env cmd =
      execWrite st (resolveTarget env cmd.utility) s (resolveNow env cmd.utility)
        env.freshUuid cmd :=
    runCommand_of_valid_write st env cmd s hwrite hne hslot
  have hrun' : (execWrite st (resolveTarget env cmd.utility) s (resolveNow env cmd.utility)
      env.freshUuid cmd).2.exitCode = .ok := by
    rw [← heq]
    exact hrun
  rcases execWrite_delegates st (resolveTarget env cmd.utility) s
      (resolveNow env cmd.utility) env.freshUuid cmd hne hrun' with
    ⟨op, eid, s', hop, hstep, hlook⟩
  refine ⟨op, eid, s', hop, hstep, ?_⟩
  simp [hstepcli, heq]
  exact hlook

theorem cli_write_error_delegates_to_core (st : CliState) (env : CliEnv) (cmd : CliCmd)
    (hparse : parseArgs env.argv = .ok (.command cmd))
    (hwrite : cmd.isRead = false) (hne : ∀ u, cmd ≠ .storeInit u)
    (s : GraphState)
    (hslot : lookupStore st (resolveTarget env cmd.utility) = .valid s)
    (e : StoreError)
    (hfail : (execWrite st (resolveTarget env cmd.utility) s (resolveNow env cmd.utility)
        env.freshUuid cmd).2 =
          errOut cmd.utility.format (exitOfStoreError e) (storeErrorMessage e)) :
    (stepCli st env).1 = st ∧
      (stepCli st env).2.exitCode = exitOfStoreError e := by
  have heq : runCommand st env cmd =
      execWrite st (resolveTarget env cmd.utility) s (resolveNow env cmd.utility)
        env.freshUuid cmd :=
    runCommand_of_valid_write st env cmd s hwrite hne hslot
  have hstepcli : stepCli st env = runCommand st env cmd := by
    simp [stepCli, hparse]
  rw [hstepcli, heq, hfail]
  simp [errOut]
  exact execWrite_error_state st _ s _ env.freshUuid cmd (by
    rw [hfail]
    cases e <;> simp [exitOfStoreError, errOut])

theorem cli_store_init_missing (st : CliState) (env : CliEnv) (u : UtilityFlags)
    (hparse : parseArgs env.argv = .ok (.command (.storeInit u)))
    (hmiss : lookupStore st (resolveTarget env u) = .missing) :
    lookupStore (stepCli st env).1 (resolveTarget env u) =
      .valid (GraphState.init 0) ∧
      (stepCli st env).2.exitCode = .ok := by
  simp [stepCli, hparse, runCommand, openStore, hmiss, execCmd, CliCmd.utility, lookup_put_same, okOut]

theorem execRead_delegates (s : GraphState) (now : Timestamp) (cmd : CliCmd) :
    execRead s now cmd = execRead s now cmd :=
  rfl

theorem cli_read_delegates_to_core (st : CliState) (env : CliEnv) (cmd : CliCmd)
    (hparse : parseArgs env.argv = .ok (.command cmd)) (hread : cmd.isRead = true)
    (s : GraphState)
    (hslot : lookupStore st (resolveTarget env cmd.utility) = .valid s) :
    (stepCli st env).2.stdout = some (terminate (execRead s (resolveNow env cmd.utility) cmd)) ∧
      (stepCli st env).2.exitCode = .ok := by
  cases cmd with
  | storeInit u =>
    simp [CliCmd.isRead] at hread
  | vocabAdd k u =>
    simp [CliCmd.isRead] at hread
  | vocabRetire k u =>
    simp [CliCmd.isRead] at hread
  | nodeRecord nid k val u =>
    simp [CliCmd.isRead] at hread
  | nodeRetire nid u =>
    simp [CliCmd.isRead] at hread
  | edgeRecord eid src dst k u =>
    simp [CliCmd.isRead] at hread
  | edgeRetire eid src dst u =>
    simp [CliCmd.isRead] at hread
  | claimAcquire nid holder exp cid u =>
    simp [CliCmd.isRead] at hread
  | claimRetire cid u =>
    simp [CliCmd.isRead] at hread
  | claimTransfer old holder exp cid u =>
    simp [CliCmd.isRead] at hread
  | storeClock u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]
  | vocabList u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]
  | nodeGet nid u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]
  | nodeList a n l u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]
  | nodeUnclaimed a n l u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]
  | nodeHistory nid u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]
  | edgeGet eid u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]
  | edgeList d u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]
  | claimList u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]
  | claimGet nid u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]
  | claimHistory nid u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]
  | eventList a l u =>
    simp [CliCmd.utility] at hslot
    simp [stepCli, hparse, runCommand, openStore, hslot, execCmd, CliCmd.utility, CliCmd.isRead, okOut]

theorem runCommand_stream (st : CliState) (env : CliEnv) (cmd : CliCmd) :
    StreamOk (runCommand st env cmd).2 := by
  cases cmd with
  | storeInit u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility]
      exact okOut_contract _
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility]
      exact okOut_contract _
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
  | storeClock u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | vocabList u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | nodeGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | nodeList a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | nodeUnclaimed a n l u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | nodeHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | edgeGet eid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | edgeList d u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | claimList u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | claimGet nid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | claimHistory nid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | eventList a l u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      exact okOut_contract _
  | vocabAdd k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      cases hsstep : step s (resolveNow env u) (.addKind k) with
      | error e =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        have hne : exitOfStoreError e ≠ .ok := by
          intro heq
          cases e <;> simp [exitOfStoreError] at heq
        exact errOut_contract _ _ _ hne
      | ok pair =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        exact okOut_contract _
  | vocabRetire k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      cases hsstep : step s (resolveNow env u) (.retireKind k) with
      | error e =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        have hne : exitOfStoreError e ≠ .ok := by
          intro heq
          cases e <;> simp [exitOfStoreError] at heq
        exact errOut_contract _ _ _ hne
      | ok pair =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        exact okOut_contract _
  | nodeRecord nid k val u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      cases hsstep : step s (resolveNow env u) (.recordNode nid k val) with
      | error e =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        have hne : exitOfStoreError e ≠ .ok := by
          intro heq
          cases e <;> simp [exitOfStoreError] at heq
        exact errOut_contract _ _ _ hne
      | ok pair =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        exact okOut_contract _
  | nodeRetire nid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      cases hsstep : step s (resolveNow env u) (.recordNode nid kRetired none) with
      | error e =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        have hne : exitOfStoreError e ≠ .ok := by
          intro heq
          cases e <;> simp [exitOfStoreError] at heq
        exact errOut_contract _ _ _ hne
      | ok pair =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        exact okOut_contract _
  | edgeRecord eid src dst k u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      cases hsstep : step s (resolveNow env u) (.recordEdge eid src dst k) with
      | error e =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        have hne : exitOfStoreError e ≠ .ok := by
          intro heq
          cases e <;> simp [exitOfStoreError] at heq
        exact errOut_contract _ _ _ hne
      | ok pair =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        exact okOut_contract _
  | edgeRetire eid src dst u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      cases hsstep : step s (resolveNow env u) (.recordEdge eid src dst kRetired) with
      | error e =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        have hne : exitOfStoreError e ≠ .ok := by
          intro heq
          cases e <;> simp [exitOfStoreError] at heq
        exact errOut_contract _ _ _ hne
      | ok pair =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        exact okOut_contract _
  | claimRetire cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      cases hsstep : step s (resolveNow env u) (.retireClaim cid) with
      | error e =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        have hne : exitOfStoreError e ≠ .ok := by
          intro heq
          cases e <;> simp [exitOfStoreError] at heq
        exact errOut_contract _ _ _ hne
      | ok pair =>
        simp [execWrite, CliCmd.writeOp, hsstep]
        exact okOut_contract _
  | claimAcquire nid holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      cases hexp : resolveExpiry (resolveNow env u) exp with
      | none =>
        simp [execWrite, hexp]
        exact errOut_contract _ _ _ (by decide)
      | some expiresAt =>
        cases hsstep : step s (resolveNow env u)
            (.acquireClaim nid holder expiresAt (cid.getD (normalizeUuid env.freshUuid))) with
        | error e =>
          simp [execWrite, hexp, CliCmd.writeOp, hsstep]
          have hne : exitOfStoreError e ≠ .ok := by
            intro heq
            cases e <;> simp [exitOfStoreError] at heq
          exact errOut_contract _ _ _ hne
        | ok pair =>
          simp [execWrite, hexp, CliCmd.writeOp, hsstep]
          exact okOut_contract _
  | claimTransfer old holder exp cid u =>
    cases hlook : lookupStore st (resolveTarget env u) with
    | missing =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | corrupt msg =>
      simp [runCommand, openStore, hlook, CliCmd.utility]
      exact errOut_contract _ _ _ (by decide)
    | valid s =>
      simp [runCommand, openStore, hlook, execCmd, CliCmd.utility, CliCmd.isRead]
      cases hexp : resolveExpiry (resolveNow env u) exp with
      | none =>
        simp [execWrite, hexp]
        exact errOut_contract _ _ _ (by decide)
      | some expiresAt =>
        cases hsstep : step s (resolveNow env u)
            (.transferClaim old holder expiresAt (cid.getD (normalizeUuid env.freshUuid))) with
        | error e =>
          simp [execWrite, hexp, CliCmd.writeOp, hsstep]
          have hne : exitOfStoreError e ≠ .ok := by
            intro heq
            cases e <;> simp [exitOfStoreError] at heq
          exact errOut_contract _ _ _ hne
        | ok pair =>
          simp [execWrite, hexp, CliCmd.writeOp, hsstep]
          exact okOut_contract _

theorem cli_exit_stream_contract (st : CliState) (env : CliEnv) :
    StreamOk (stepCli st env).2 ∧ StoreErrorExitBijection := by
  refine ⟨?_, storeError_exit_bijection⟩
  unfold stepCli
  cases hp : parseArgs env.argv with
  | error c =>
    exact errOut_contract _ _ _ (by decide)
  | ok p =>
    cases p with
    | help _ =>
      exact okOut_contract _
    | version =>
      exact okOut_contract _
    | command cmd =>
      exact runCommand_stream st env cmd

theorem parse_error_is_usage (st : CliState) (env : CliEnv)
    (h : parseArgs env.argv = .error .usageError) :
    (stepCli st env).2.exitCode = .usageError ∧ (stepCli st env).1 = st := by
  simp [stepCli, h, errOut]

theorem parseHelp_leading_flag (flag : String) (xs : List String)
    (hflag : isFlag flag = true) (hhelp : flag :: xs ≠ ["--help"]) :
    parseHelp (flag :: xs) = none := by
  cases xs with
  | nil =>
    by_cases hh : flag = "--help"
    · exact (hhelp (by simp [hh])).elim
    · simp [parseHelp]
  | cons a rest =>
    cases rest with
    | nil =>
      by_cases ha : a = "--help"
      · subst ha
        have hinit : flag ≠ "init" := by
          intro h
          subst h
          simp [isFlag] at hflag
        have hspace : isHelpSpace flag = false := by
          unfold isHelpSpace
          simp
          refine ⟨⟨⟨⟨⟨?_, ?_⟩, ?_⟩, ?_⟩, ?_⟩, ?_⟩
          all_goals
            intro h
            subst h
            simp [isFlag] at hflag
        simp [parseHelp, hspace]
      · simp [parseHelp, ha]
    | cons b rest2 =>
      cases rest2 with
      | nil =>
        by_cases hb : b = "--help"
        · subst hb
          have hleaf : isHelpLeaf flag a = false := by
            unfold isHelpLeaf
            split <;> first
              | rfl
              | (rename_i heq; cases heq; simp [isFlag] at hflag)
          simp [parseHelp, hleaf]
        · simp [parseHelp, hb]
      | cons _ _ =>
        simp [parseHelp]

theorem leading_flag_usage (st : CliState) (env : CliEnv) (flag : String)
    (hflag : isFlag flag = true) (hne : env.argv.head? = some flag)
    (hhelp : env.argv ≠ ["--help"]) (hversion : env.argv ≠ ["--version"]) :
    (stepCli st env).2.exitCode = .usageError := by
  cases hargv : env.argv with
  | nil =>
    simp [hargv] at hne
  | cons x xs =>
    have hx : x = flag := by
      simpa [hargv] using hne
    subst hx
    have hph : parseHelp (x :: xs) = none :=
      parseHelp_leading_flag x xs hflag (by simpa [hargv] using hhelp)
    cases xs with
    | nil =>
      by_cases hv : x = "--version"
      · exact (hversion (by simp [hargv, hv])).elim
      · have hi : x ≠ "init" := by
          intro hx
          subst hx
          simp [isFlag] at hflag
        simp [stepCli, parseArgs, hph, hargv, hv, hi, errOut]
    | cons action rest =>
      have hi : x ≠ "init" := by
        intro hx
        subst hx
        simp [isFlag] at hflag
      have hparse : parseArgs (x :: action :: rest) = .error .usageError := by
        have hred :
            parseArgs (x :: action :: rest) =
              match parseHelp (x :: action :: rest) with
              | some topic => .ok (.help topic)
              | none =>
                match parseCommand x action rest with
                | some cmd => .ok (.command cmd)
                | none => .error .usageError := by
          simp [parseArgs]
        rw [hred, hph]
        cases hc : parseCommand x action rest with
        | none =>
          rfl
        | some cmd =>
          have hs := parseCommand_names x action rest cmd hc
          have hspace : cmd.spaceName = x := hs.1
          have hnot : isFlag x = false := by
            cases cmd <;> simp [CliCmd.spaceName] at hspace
            all_goals
              rw [← hspace]
              simp [isFlag]
          simp [hflag] at hnot
      simp [stepCli, hargv, hparse, errOut]

theorem duplicate_db_usage (raw : RawFlags) (v1 v2 : String) (more : List String)
    (h : raw.db = some v1) :
    parseFlagList ("--db" :: v2 :: more) raw = none := by
  simp [parseFlagList, h, setOnce]

theorem unknown_flag_rejected (raw : RawFlags) :
    parseFlagList ["--nope"] raw = none := by
  simp [parseFlagList]

theorem exclusive_from_to_rejected (a b : String)
    (ha : isFlag a = false) (hb : isFlag b = false) :
    parseEdge "list" [] ["--from", a, "--to", b] = none := by
  unfold parseEdge
  have hflags : parseFlagList ["--from", a, "--to", b] emptyRaw =
      some { emptyRaw with fromNode := some a, toNode := some b } := by
    unfold parseFlagList
    simp [ha, emptyRaw, setOnce]
    unfold parseFlagList
    simp [hb, setOnce]
    rfl
  simp [hflags]

theorem expiry_both_rejected (raw : RawFlags) (t : Timestamp) (d : Int)
    (hex : raw.expiresAt = some t) (httl : raw.ttl = some d) :
    expiryOf raw = none := by
  simp [expiryOf, hex, httl]

theorem parse_failure_usage (st : CliState) (env : CliEnv)
    (h : parseArgs env.argv = .error .usageError) :
    (stepCli st env).2.exitCode = .usageError := by
  simp [stepCli, h, errOut]

theorem invalid_positional_claim_retire (st : CliState) (env : CliEnv)
    (hargv : env.argv = ["claim", "retire", "not-a-uuid"]) :
    (stepCli st env).2.exitCode = .usageError := by
  have hbad : isUuid "not-a-uuid" = false := by
    decide
  have hparse : parseArgs env.argv = .error .usageError := by
    simp [hargv, parseArgs, parseHelp, parseCommand, parsedFor, parseClaim, takePositionals, isFlag,
      parseFlagList, emptyRaw, hbad]
  exact parse_failure_usage st env hparse

theorem invalid_positional_claim_transfer (st : CliState) (env : CliEnv)
    (hargv : env.argv = ["claim", "transfer", "not-a-uuid", "holder"]) :
    (stepCli st env).2.exitCode = .usageError := by
  have hbad : isUuid "not-a-uuid" = false := by
    decide
  have hparse : parseArgs env.argv = .error .usageError := by
    simp [hargv, parseArgs, parseHelp, parseCommand, parsedFor, parseClaim, takePositionals, isFlag,
      parseFlagList, emptyRaw, hbad]
  exact parse_failure_usage st env hparse

theorem stepCli_store_error_exit (e : StoreError) :
    (exitOfStoreError e).toNat = 3 ∨ (exitOfStoreError e).toNat = 4 ∨
      (exitOfStoreError e).toNat = 5 ∨ (exitOfStoreError e).toNat = 6 :=
  storeError_exit_bijection.1 e

end FlygraphCliSpec
