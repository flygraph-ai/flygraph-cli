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

inductive NodeView where
  | rows
  | nodes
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
  view : NodeView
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
  | nodeReady (allOf noneOf dependsOn doneKind : List Kind) (limit : Nat) (u : UtilityFlags)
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
  | .nodeReady _ _ _ _ _ u => u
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
  | .nodeReady _ _ _ _ _ _ => "node"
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
  | .nodeReady _ _ _ _ _ _ => "ready"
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
  | .nodeReady _ _ _ _ _ _ => true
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

def isHelpFlag (s : String) : Bool :=
  s == "--help" || s == "-h"

def isVersionFlag (s : String) : Bool :=
  s == "--version" || s == "-V"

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
  view : Option NodeView
  dependsOn : List Kind
  doneKind : List Kind
  deriving DecidableEq, Repr

def emptyRaw : RawFlags :=
  { db := none, now := none, format := none, value := none, allOf := [], noneOf := [],
    limit := none, fromNode := none, toNode := none, expiresAt := none, ttl := none,
    claimId := none, after := none, view := none, dependsOn := [], doneKind := [] }

def parseFormat (s : String) : Option OutputFormat :=
  if s == "text" then some .text
  else if s == "json" then some .json
  else none

def parseView (s : String) : Option NodeView :=
  if s == "rows" then some .rows
  else if s == "nodes" then some .nodes
  else none

def setOnce {α : Type} (cur : Option α) (v : α) : Option (Option α) :=
  match cur with
  | none => some (some v)
  | some _ => none

def splitEqGo : List Char → List Char → String × Option String
  | [], acc => (String.ofList acc.reverse, none)
  | c :: rest, acc =>
    if c == '=' then (String.ofList acc.reverse, some (String.ofList rest))
    else splitEqGo rest (c :: acc)

def splitEqFlag (tok : String) : String × Option String :=
  if !(tok.startsWith "--") then (tok, none)
  else splitEqGo tok.toList []

def isGlobalName (name : String) : Bool :=
  name == "--db" || name == "--now" || name == "--format"

def isKnownFlag (name : String) : Bool :=
  isGlobalName name || name == "--value" || name == "--all-of" || name == "--none-of" ||
    name == "--limit" || name == "--from" || name == "--to" || name == "--expires-at" ||
    name == "--ttl" || name == "--claim-id" || name == "--after" || name == "--view" ||
    name == "--depends-on" || name == "--done-kind"

def applyFlag (name value : String) (raw : RawFlags) : Option RawFlags :=
  match name with
  | "--db" =>
    if value.isEmpty || isFlag value then none
    else
      match setOnce raw.db value with
      | some db => some { raw with db := db }
      | none => none
  | "--now" =>
    match parseI64 value, setOnce raw.now 0 with
    | some t, some _ => some { raw with now := some t }
    | _, _ => none
  | "--format" =>
    match parseFormat value, raw.format with
    | some fmt, none => some { raw with format := some fmt }
    | _, _ => none
  | "--value" =>
    match setOnce raw.value value with
    | some v => some { raw with value := v }
    | none => none
  | "--all-of" =>
    if isFlag value then none else some { raw with allOf := raw.allOf ++ [value] }
  | "--none-of" =>
    if isFlag value then none else some { raw with noneOf := raw.noneOf ++ [value] }
  | "--limit" =>
    match parseNatLimit value, raw.limit with
    | some n, none => some { raw with limit := some n }
    | _, _ => none
  | "--from" =>
    if isFlag value then none
    else
      match setOnce raw.fromNode value with
      | some fromNode => some { raw with fromNode := fromNode }
      | none => none
  | "--to" =>
    if isFlag value then none
    else
      match setOnce raw.toNode value with
      | some toNode => some { raw with toNode := toNode }
      | none => none
  | "--expires-at" =>
    match parseI64 value, raw.expiresAt with
    | some t, none => some { raw with expiresAt := some t }
    | _, _ => none
  | "--ttl" =>
    match parseI64 value, raw.ttl with
    | some t, none => some { raw with ttl := some t }
    | _, _ => none
  | "--claim-id" =>
    if !isUuid value then none
    else
      match setOnce raw.claimId (normalizeUuid value) with
      | some claimId => some { raw with claimId := claimId }
      | none => none
  | "--after" =>
    match parseEventId value, raw.after with
    | some n, none => some { raw with after := some n }
    | _, _ => none
  | "--view" =>
    match parseView value, raw.view with
    | some v, none => some { raw with view := some v }
    | _, _ => none
  | "--depends-on" =>
    if isFlag value then none else some { raw with dependsOn := raw.dependsOn ++ [value] }
  | "--done-kind" =>
    if isFlag value then none else some { raw with doneKind := raw.doneKind ++ [value] }
  | _ => none

def nextFlag (flag : String) (rest : List String) : Option (String × String × List String) :=
  let (name, eqv) := splitEqFlag flag
  match eqv with
  | some v => some (name, v, rest)
  | none =>
    match rest with
    | v :: more => some (name, v, more)
    | [] => none

def parseFlagList : List String → RawFlags → Option RawFlags
  | [], raw => some raw
  | flag :: rest, raw =>
    let (name, eqv) := splitEqFlag flag
    match eqv with
    | some value =>
      match applyFlag name value raw with
      | some raw' => parseFlagList rest raw'
      | none => none
    | none =>
      match rest with
      | [] => none
      | value :: more =>
        match applyFlag name value raw with
        | some raw' => parseFlagList more raw'
        | none => none

def takeGlobalTokens : List String → List String × List String
  | [] => ([], [])
  | flag :: rest =>
    let (name, eqv) := splitEqFlag flag
    if !isGlobalName name then ([], flag :: rest)
    else
      match eqv with
      | some _ =>
        let (gs, rem) := takeGlobalTokens rest
        (flag :: gs, rem)
      | none =>
        match rest with
        | v :: more =>
          let (gs, rem) := takeGlobalTokens more
          (flag :: v :: gs, rem)
        | [] => ([flag], [])

def utilityOf (raw : RawFlags) : UtilityFlags :=
  { db := raw.db, now := raw.now, format := raw.format.getD .json, view := raw.view.getD .rows }

def noCommandFlags (raw : RawFlags) : Bool :=
  raw.value.isNone && raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.limit.isNone &&
    raw.fromNode.isNone && raw.toNode.isNone && raw.expiresAt.isNone && raw.ttl.isNone &&
    raw.claimId.isNone && raw.after.isNone && raw.view.isNone && raw.dependsOn.isEmpty &&
    raw.doneKind.isEmpty

def noViewCommandFlags (raw : RawFlags) : Bool :=
  raw.value.isNone && raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.limit.isNone &&
    raw.fromNode.isNone && raw.toNode.isNone && raw.expiresAt.isNone && raw.ttl.isNone &&
    raw.claimId.isNone && raw.after.isNone && raw.dependsOn.isEmpty && raw.doneKind.isEmpty

def nodeFilterFlagsOk (raw : RawFlags) : Bool :=
  raw.value.isNone && raw.fromNode.isNone && raw.toNode.isNone && raw.expiresAt.isNone &&
    raw.ttl.isNone && raw.claimId.isNone && raw.after.isNone && raw.dependsOn.isEmpty &&
    raw.doneKind.isEmpty

def nodeReadyFlagsOk (raw : RawFlags) : Bool :=
  raw.value.isNone && raw.fromNode.isNone && raw.toNode.isNone && raw.expiresAt.isNone &&
    raw.ttl.isNone && raw.claimId.isNone && raw.after.isNone

def noExtraFlags (raw : RawFlags) : Bool :=
  raw.view.isNone && raw.dependsOn.isEmpty && raw.doneKind.isEmpty

def expiryOf (raw : RawFlags) : Option ExpirySpec :=
  match raw.expiresAt, raw.ttl with
  | some t, none => some (.expiresAt t)
  | none, some d => some (.ttl d)
  | _, _ => none

def parseStore (action : String) (pos flags : List String) (raw0 : RawFlags) : Option CliCmd :=
  match parseFlagList flags raw0 with
  | none => none
  | some raw =>
    if !noCommandFlags raw then none
    else
      let u := utilityOf raw
      match action, pos with
      | "init", [] => some (.storeInit u)
      | "clock", [] => some (.storeClock u)
      | _, _ => none

def parseVocab (action : String) (pos flags : List String) (raw0 : RawFlags) : Option CliCmd :=
  match parseFlagList flags raw0 with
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

def parseNode (action : String) (pos flags : List String) (raw0 : RawFlags) : Option CliCmd :=
  match parseFlagList flags raw0 with
  | none => none
  | some raw =>
    let u := utilityOf raw
    match action, pos with
    | "record", [nid, k] =>
      if raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.limit.isNone && raw.fromNode.isNone &&
          raw.toNode.isNone && raw.expiresAt.isNone && raw.ttl.isNone && raw.claimId.isNone &&
          raw.after.isNone && noExtraFlags raw then
        some (.nodeRecord nid k raw.value u)
      else none
    | "retire", [nid] =>
      if noCommandFlags raw then some (.nodeRetire nid u) else none
    | "get", [nid] =>
      if noViewCommandFlags raw then some (.nodeGet nid u) else none
    | "list", [] =>
      if nodeFilterFlagsOk raw then
        some (.nodeList raw.allOf raw.noneOf (raw.limit.getD defaultLimit) u)
      else none
    | "unclaimed", [] =>
      if nodeFilterFlagsOk raw then
        some (.nodeUnclaimed raw.allOf raw.noneOf (raw.limit.getD defaultLimit) u)
      else none
    | "ready", [] =>
      if nodeReadyFlagsOk raw then
        some (.nodeReady raw.allOf raw.noneOf raw.dependsOn raw.doneKind
          (raw.limit.getD defaultLimit) u)
      else none
    | "history", [nid] =>
      if noCommandFlags raw then some (.nodeHistory nid u) else none
    | _, _ => none

def parseEdge (action : String) (pos flags : List String) (raw0 : RawFlags) : Option CliCmd :=
  match parseFlagList flags raw0 with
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
          raw.expiresAt.isNone && raw.ttl.isNone && raw.claimId.isNone && raw.after.isNone &&
          noExtraFlags raw then
        match raw.fromNode, raw.toNode with
        | none, none => some (.edgeList .all u)
        | some nid, none => some (.edgeList (.fromNode nid) u)
        | none, some nid => some (.edgeList (.toNode nid) u)
        | some _, some _ => none
      else none
    | _, _ => none

def parseClaim (action : String) (pos flags : List String) (raw0 : RawFlags) : Option CliCmd :=
  match parseFlagList flags raw0 with
  | none => none
  | some raw =>
    let u := utilityOf raw
    match action, pos with
    | "acquire", [nid, holder] =>
      if raw.value.isNone && raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.limit.isNone &&
          raw.fromNode.isNone && raw.toNode.isNone && raw.after.isNone && noExtraFlags raw then
        match expiryOf raw with
        | some exp => some (.claimAcquire nid holder exp raw.claimId u)
        | none => none
      else none
    | "retire", [cid] =>
      if isUuid cid && noCommandFlags raw then some (.claimRetire (normalizeUuid cid) u) else none
    | "transfer", [oldCid, holder] =>
      if isUuid oldCid && raw.value.isNone && raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.limit.isNone &&
          raw.fromNode.isNone && raw.toNode.isNone && raw.after.isNone && noExtraFlags raw then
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

def parseEvent (action : String) (pos flags : List String) (raw0 : RawFlags) : Option CliCmd :=
  match parseFlagList flags raw0 with
  | none => none
  | some raw =>
    let u := utilityOf raw
    match action, pos with
    | "list", [] =>
      if raw.value.isNone && raw.allOf.isEmpty && raw.noneOf.isEmpty && raw.fromNode.isNone &&
          raw.toNode.isNone && raw.expiresAt.isNone && raw.ttl.isNone && raw.claimId.isNone &&
          noExtraFlags raw then
        some (.eventList (raw.after.getD 0) (raw.limit.getD defaultLimit) u)
      else none
    | _, _ => none

def parsedFor (space action : String) (pos flags : List String) (raw0 : RawFlags) : Option CliCmd :=
  match space with
  | "store" => parseStore action pos flags raw0
  | "vocab" => parseVocab action pos flags raw0
  | "node" => parseNode action pos flags raw0
  | "edge" => parseEdge action pos flags raw0
  | "claim" => parseClaim action pos flags raw0
  | "event" => parseEvent action pos flags raw0
  | _ => none

def parseCommand (space action : String) (rest : List String) (raw0 : RawFlags) : Option CliCmd :=
  match parsedFor space action (takePositionals rest).1 (takePositionals rest).2 raw0 with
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
  | "node", "ready" => true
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

def helpTopicOf : List String → Option HelpTopic
  | [] => some .root
  | ["init"] => some (.leaf "store" "init")
  | ["ready"] => some (.leaf "node" "ready")
  | [space] =>
    if isHelpSpace space then some (.space space) else none
  | [space, action] =>
    if isHelpLeaf space action then some (.leaf space action) else none
  | _ => none

def helpWalk : List String → Nat → List String → RawFlags → Option (Nat × List String × RawFlags)
  | [], n, pos, raw => some (n, pos.reverse, raw)
  | t :: rest, n, pos, raw =>
    if isHelpFlag t then helpWalk rest (n + 1) pos raw
    else if isVersionFlag t then none
    else
      let (name, eqv) := splitEqFlag t
      if isGlobalName name then
        match eqv with
        | some v =>
          match applyFlag name v raw with
          | some raw' => helpWalk rest n pos raw'
          | none => none
        | none =>
          match rest with
          | v :: more =>
            match applyFlag name v raw with
            | some raw' => helpWalk more n pos raw'
            | none => none
          | [] => none
      else if isFlag t then none
      else helpWalk rest n (t :: pos) raw

def dropHelpCommand (pos : List String) : List String :=
  match pos with
  | "help" :: rest => rest
  | _ => pos

def parseHelp (argv : List String) : Option HelpTopic :=
  match helpWalk argv 0 [] emptyRaw with
  | none => none
  | some (n, pos, _) =>
    if n > 1 then none
    else if n == 1 then helpTopicOf pos
    else
      match pos with
      | "help" :: rest => helpTopicOf rest
      | _ => none

def parseMain (argv : List String) : Option Parsed :=
  let (lead, rest) := takeGlobalTokens argv
  match parseFlagList lead emptyRaw with
  | none => none
  | some raw0 =>
    match rest with
    | "init" :: more =>
      match parseStore "init" (takePositionals more).1 (takePositionals more).2 raw0 with
      | some cmd => some (.command cmd)
      | none => none
    | "ready" :: more =>
      match parseNode "ready" (takePositionals more).1 (takePositionals more).2 raw0 with
      | some cmd => some (.command cmd)
      | none => none
    | space :: action :: more =>
      match parseCommand space action more raw0 with
      | some cmd => some (.command cmd)
      | none => none
    | _ => none

def parseArgsOk (argv : List String) : Option Parsed :=
  match parseHelp argv with
  | some topic => some (.help topic)
  | none =>
    if argv == ["--version"] || argv == ["-V"] then some .version
    else parseMain argv

inductive UsageReason where
  | missingCommand
  | unknownCommand (name : String)
  | unknownFlag (flag : String)
  | duplicateFlag (flag : String)
  | missingValue (flag : String)
  | invalidValue (flag : String)
  | flagNotAllowed (flag : String)
  | missingExpiry
  | exclusiveExpiry
  | exclusiveFromTo
  | missingArgument (name : String)
  | unexpectedArgument (arg : String)
  | invalidArgument (arg : String)
  deriving DecidableEq, Repr

def usageMessage : UsageReason → String
  | .missingCommand => "missing command"
  | .unknownCommand name => "unknown command: " ++ name
  | .unknownFlag flag => "unknown flag: " ++ flag
  | .duplicateFlag flag => "duplicate flag: " ++ flag
  | .missingValue flag => "missing value for flag: " ++ flag
  | .invalidValue flag => "invalid value for flag: " ++ flag
  | .flagNotAllowed flag => "flag not allowed: " ++ flag
  | .missingExpiry => "missing required flag: --ttl or --expires-at"
  | .exclusiveExpiry => "conflicting flags: --ttl and --expires-at"
  | .exclusiveFromTo => "conflicting flags: --from and --to"
  | .missingArgument name => "missing argument: " ++ name
  | .unexpectedArgument arg => "unexpected argument: " ++ arg
  | .invalidArgument arg => "invalid argument: " ++ arg

def countFlags (p : String → Bool) : List String → Nat
  | [] => 0
  | x :: xs => (if p x then 1 else 0) + countFlags p xs

def firstMatch (p : String → Bool) : List String → Option String
  | [] => none
  | x :: xs => if p x then some x else firstMatch p xs

def flagDup (name : String) (raw : RawFlags) : Bool :=
  match name with
  | "--db" => raw.db.isSome
  | "--now" => raw.now.isSome
  | "--format" => raw.format.isSome
  | "--value" => raw.value.isSome
  | "--limit" => raw.limit.isSome
  | "--from" => raw.fromNode.isSome
  | "--to" => raw.toNode.isSome
  | "--expires-at" => raw.expiresAt.isSome
  | "--ttl" => raw.ttl.isSome
  | "--claim-id" => raw.claimId.isSome
  | "--after" => raw.after.isSome
  | "--view" => raw.view.isSome
  | _ => false

def diagnoseFlagValue (name value : String) (raw : RawFlags) : Option UsageReason :=
  if flagDup name raw then some (.duplicateFlag name)
  else
    match applyFlag name value raw with
    | some _ => none
    | none => some (.invalidValue name)

def diagnoseFlags : List String → RawFlags → Except UsageReason RawFlags
  | [], raw => .ok raw
  | flag :: rest, raw =>
    let (name, eqv) := splitEqFlag flag
    if isHelpFlag flag || isVersionFlag flag || flag.startsWith "--help=" || flag.startsWith "--version=" then
      .error (.flagNotAllowed (if flag.startsWith "--help" || flag == "-h" then "--help" else "--version"))
    else if !isKnownFlag name then
      .error (.unknownFlag name)
    else
      match eqv with
      | some v =>
        match diagnoseFlagValue name v raw with
        | some r => .error r
        | none =>
          match applyFlag name v raw with
          | some raw' => diagnoseFlags rest raw'
          | none => .error (.invalidValue name)
      | none =>
        match rest with
        | [] => .error (.missingValue name)
        | v :: more =>
          match diagnoseFlagValue name v raw with
          | some r => .error r
          | none =>
            match applyFlag name v raw with
            | some raw' => diagnoseFlags more raw'
            | none => .error (.invalidValue name)

def firstDisallowed (space action : String) (raw : RawFlags) : Option String :=
  match space, action with
  | "node", "record" =>
    if !raw.allOf.isEmpty then some "--all-of"
    else if !raw.noneOf.isEmpty then some "--none-of"
    else if raw.limit.isSome then some "--limit"
    else if raw.fromNode.isSome then some "--from"
    else if raw.toNode.isSome then some "--to"
    else if raw.expiresAt.isSome then some "--expires-at"
    else if raw.ttl.isSome then some "--ttl"
    else if raw.claimId.isSome then some "--claim-id"
    else if raw.after.isSome then some "--after"
    else if raw.view.isSome then some "--view"
    else if !raw.dependsOn.isEmpty then some "--depends-on"
    else if !raw.doneKind.isEmpty then some "--done-kind"
    else none
  | "node", "list" | "node", "unclaimed" =>
    if raw.value.isSome then some "--value"
    else if raw.fromNode.isSome then some "--from"
    else if raw.toNode.isSome then some "--to"
    else if raw.expiresAt.isSome then some "--expires-at"
    else if raw.ttl.isSome then some "--ttl"
    else if raw.claimId.isSome then some "--claim-id"
    else if raw.after.isSome then some "--after"
    else if !raw.dependsOn.isEmpty then some "--depends-on"
    else if !raw.doneKind.isEmpty then some "--done-kind"
    else none
  | "node", "ready" =>
    if raw.value.isSome then some "--value"
    else if raw.fromNode.isSome then some "--from"
    else if raw.toNode.isSome then some "--to"
    else if raw.expiresAt.isSome then some "--expires-at"
    else if raw.ttl.isSome then some "--ttl"
    else if raw.claimId.isSome then some "--claim-id"
    else if raw.after.isSome then some "--after"
    else none
  | "node", "get" =>
    if raw.value.isSome then some "--value"
    else if !raw.allOf.isEmpty then some "--all-of"
    else if !raw.noneOf.isEmpty then some "--none-of"
    else if raw.limit.isSome then some "--limit"
    else if raw.fromNode.isSome then some "--from"
    else if raw.toNode.isSome then some "--to"
    else if raw.expiresAt.isSome then some "--expires-at"
    else if raw.ttl.isSome then some "--ttl"
    else if raw.claimId.isSome then some "--claim-id"
    else if raw.after.isSome then some "--after"
    else if !raw.dependsOn.isEmpty then some "--depends-on"
    else if !raw.doneKind.isEmpty then some "--done-kind"
    else none
  | "edge", "list" =>
    if raw.value.isSome then some "--value"
    else if !raw.allOf.isEmpty then some "--all-of"
    else if !raw.noneOf.isEmpty then some "--none-of"
    else if raw.limit.isSome then some "--limit"
    else if raw.expiresAt.isSome then some "--expires-at"
    else if raw.ttl.isSome then some "--ttl"
    else if raw.claimId.isSome then some "--claim-id"
    else if raw.after.isSome then some "--after"
    else if raw.view.isSome then some "--view"
    else if !raw.dependsOn.isEmpty then some "--depends-on"
    else if !raw.doneKind.isEmpty then some "--done-kind"
    else none
  | "claim", "acquire" | "claim", "transfer" =>
    if raw.value.isSome then some "--value"
    else if !raw.allOf.isEmpty then some "--all-of"
    else if !raw.noneOf.isEmpty then some "--none-of"
    else if raw.limit.isSome then some "--limit"
    else if raw.fromNode.isSome then some "--from"
    else if raw.toNode.isSome then some "--to"
    else if raw.after.isSome then some "--after"
    else if raw.view.isSome then some "--view"
    else if !raw.dependsOn.isEmpty then some "--depends-on"
    else if !raw.doneKind.isEmpty then some "--done-kind"
    else none
  | "event", "list" =>
    if raw.value.isSome then some "--value"
    else if !raw.allOf.isEmpty then some "--all-of"
    else if !raw.noneOf.isEmpty then some "--none-of"
    else if raw.fromNode.isSome then some "--from"
    else if raw.toNode.isSome then some "--to"
    else if raw.expiresAt.isSome then some "--expires-at"
    else if raw.ttl.isSome then some "--ttl"
    else if raw.claimId.isSome then some "--claim-id"
    else if raw.view.isSome then some "--view"
    else if !raw.dependsOn.isEmpty then some "--depends-on"
    else if !raw.doneKind.isEmpty then some "--done-kind"
    else none
  | _, _ =>
    if raw.value.isSome then some "--value"
    else if !raw.allOf.isEmpty then some "--all-of"
    else if !raw.noneOf.isEmpty then some "--none-of"
    else if raw.limit.isSome then some "--limit"
    else if raw.fromNode.isSome then some "--from"
    else if raw.toNode.isSome then some "--to"
    else if raw.expiresAt.isSome then some "--expires-at"
    else if raw.ttl.isSome then some "--ttl"
    else if raw.claimId.isSome then some "--claim-id"
    else if raw.after.isSome then some "--after"
    else if raw.view.isSome then some "--view"
    else if !raw.dependsOn.isEmpty then some "--depends-on"
    else if !raw.doneKind.isEmpty then some "--done-kind"
    else none

def expectedPositionals : String → String → List String
  | "store", "init" => []
  | "store", "clock" => []
  | "vocab", "list" => []
  | "vocab", "add" => ["kind"]
  | "vocab", "retire" => ["kind"]
  | "node", "record" => ["node_id", "kind"]
  | "node", "retire" => ["node_id"]
  | "node", "get" => ["node_id"]
  | "node", "list" => []
  | "node", "unclaimed" => []
  | "node", "ready" => []
  | "node", "history" => ["node_id"]
  | "edge", "record" => ["edge_id", "src_node_id", "dst_node_id", "kind"]
  | "edge", "retire" => ["edge_id", "src_node_id", "dst_node_id"]
  | "edge", "get" => ["edge_id"]
  | "edge", "list" => []
  | "claim", "acquire" => ["node_id", "holder"]
  | "claim", "retire" => ["claim_id"]
  | "claim", "transfer" => ["claim_id", "holder"]
  | "claim", "list" => []
  | "claim", "get" => ["node_id"]
  | "claim", "history" => ["node_id"]
  | "event", "list" => []
  | _, _ => []

def diagnosePositionals (space action : String) (pos : List String) : UsageReason :=
  let need := expectedPositionals space action
  if pos.length < need.length then
    .missingArgument (need.getD pos.length "argument")
  else if pos.length > need.length then
    .unexpectedArgument (pos.getD need.length "")
  else if (space == "claim" && action == "retire") || (space == "claim" && action == "transfer") then
    match pos with
    | cid :: _ => if isUuid cid then .invalidArgument cid else .invalidArgument cid
    | [] => .missingArgument "claim_id"
  else .invalidArgument (pos.getD 0 "")

def diagnoseConstraints (space action : String) (raw : RawFlags) : Option UsageReason :=
  if space == "edge" && action == "list" && raw.fromNode.isSome && raw.toNode.isSome then
    some .exclusiveFromTo
  else if (space == "claim" && action == "acquire") || (space == "claim" && action == "transfer") then
    match raw.expiresAt, raw.ttl with
    | some _, some _ => some .exclusiveExpiry
    | none, none => some .missingExpiry
    | _, _ => none
  else none

def diagnoseLeaf (space action : String) (rest : List String) (raw0 : RawFlags) : UsageReason :=
  let (pos, flags) := takePositionals rest
  match diagnoseFlags flags raw0 with
  | .error r => r
  | .ok raw =>
    match firstDisallowed space action raw with
    | some flag => .flagNotAllowed flag
    | none =>
      match diagnoseConstraints space action raw with
      | some r => r
      | none => diagnosePositionals space action pos

def diagnoseShape (rest : List String) (raw0 : RawFlags) : UsageReason :=
  match rest with
  | [] => .missingCommand
  | tok :: more =>
    if tok == "init" then diagnoseLeaf "store" "init" more raw0
    else if tok == "ready" then diagnoseLeaf "node" "ready" more raw0
    else if isFlag tok then
      match diagnoseFlags rest raw0 with
      | .error r => r
      | .ok _ => .missingCommand
    else if !isHelpSpace tok then .unknownCommand tok
    else
      match more with
      | [] => .missingArgument "action"
      | action :: more2 =>
        if isFlag action then
          match diagnoseFlags more raw0 with
          | .error r => r
          | .ok _ => .missingArgument "action"
        else if !isHelpLeaf tok action then .unknownCommand action
        else diagnoseLeaf tok action more2 raw0

def diagnoseHelpPos (pos : List String) : UsageReason :=
  match pos with
  | [] => .missingCommand
  | ["init"] => .missingCommand
  | ["ready"] => .missingCommand
  | [space] =>
    if isHelpSpace space then .missingCommand else .unknownCommand space
  | [space, action] =>
    if isHelpLeaf space action then .missingCommand
    else if isHelpSpace space then .unknownCommand action
    else .unknownCommand space
  | extra :: _ => .unexpectedArgument extra

def diagnoseHelpWalk : List String → RawFlags → Except UsageReason (List String)
  | [], _ => .ok []
  | t :: rest, raw =>
    if isHelpFlag t then diagnoseHelpWalk rest raw
    else if isVersionFlag t then .error (.flagNotAllowed t)
    else if t.startsWith "--help=" then .error (.unknownFlag "--help")
    else if t.startsWith "--version=" then .error (.unknownFlag "--version")
    else
      let (name, eqv) := splitEqFlag t
      if isGlobalName name then
        match eqv with
        | some v =>
          match diagnoseFlagValue name v raw with
          | some r => .error r
          | none =>
            match applyFlag name v raw with
            | some raw' => diagnoseHelpWalk rest raw'
            | none => .error (.invalidValue name)
        | none =>
          match rest with
          | [] => .error (.missingValue name)
          | v :: more =>
            match diagnoseFlagValue name v raw with
            | some r => .error r
            | none =>
              match applyFlag name v raw with
              | some raw' => diagnoseHelpWalk more raw'
              | none => .error (.invalidValue name)
      else if isFlag t then
        if isKnownFlag name then .error (.flagNotAllowed name)
        else .error (.unknownFlag name)
      else
        match diagnoseHelpWalk rest raw with
        | .error r => .error r
        | .ok pos => .ok (t :: pos)

def diagnoseHelp (argv : List String) : UsageReason :=
  let hc := countFlags isHelpFlag argv
  if hc > 1 then .duplicateFlag "--help"
  else
    match firstMatch isVersionFlag argv with
    | some v => .flagNotAllowed v
    | none =>
      match diagnoseHelpWalk argv emptyRaw with
      | .error r => r
      | .ok pos =>
        let topicPos := if hc == 0 then dropHelpCommand pos else pos
        diagnoseHelpPos topicPos

def diagnoseVersion (argv : List String) : UsageReason :=
  match argv with
  | [] => .missingCommand
  | tok :: rest =>
    if isVersionFlag tok then
      match rest with
      | extra :: _ =>
        if isHelpFlag extra then .flagNotAllowed extra
        else if isFlag extra then
          let (name, _) := splitEqFlag extra
          if isKnownFlag name then .flagNotAllowed name else .unknownFlag name
        else .unexpectedArgument extra
      | [] => .missingCommand
    else .unexpectedArgument tok

def helpRequested (argv : List String) : Bool :=
  countFlags isHelpFlag argv > 0 ||
    match (takeGlobalTokens argv).2 with
    | "help" :: _ => true
    | _ => false

def diagnoseUsage (argv : List String) : UsageReason :=
  if helpRequested argv then diagnoseHelp argv
  else if countFlags isVersionFlag argv > 0 ||
      (match firstMatch (fun t => t.startsWith "--version=") argv with | some _ => true | none => false) then
    diagnoseVersion argv
  else
    let (lead, rest) := takeGlobalTokens argv
    match diagnoseFlags lead emptyRaw with
    | .error r => r
    | .ok raw0 => diagnoseShape rest raw0

def parseArgs (argv : List String) : Except UsageReason Parsed :=
  match parseArgsOk argv with
  | some p => .ok p
  | none => .error (diagnoseUsage argv)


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

def groupNodeRows (rows : List NodeRow) : List (NodeId × List NodeRow) :=
  (distinctIds (rows.map (·.nodeId))).map fun nid =>
    (nid, rows.filter fun r => r.nodeId == nid)

def renderKindJson (r : NodeRow) : String :=
  "{\"event_id\":" ++ toString r.eventId ++ ",\"kind\":" ++ jsonEscape r.kind ++
    ",\"value\":" ++ jsonOptString r.value ++ "}"

def renderNodeGroupJson (g : NodeId × List NodeRow) : String :=
  "{\"node_id\":" ++ jsonEscape g.1 ++ ",\"kinds\":" ++ jsonArray (g.2.map renderKindJson) ++ "}"

def renderNodes (fmt : OutputFormat) (view : NodeView) (rows : List NodeRow) : String :=
  match fmt, view with
  | .text, _ => joinLines (rows.map renderNodeText)
  | .json, .rows => jsonArray (rows.map renderNodeJson)
  | .json, .nodes => jsonArray ((groupNodeRows rows).map renderNodeGroupJson)

def dstDone (s : GraphState) (doneKind : List Kind) (nid : NodeId) : Bool :=
  doneKind.any fun k => s.carries nid k

def nodeBlocked (s : GraphState) (dependsOn doneKind : List Kind) (nid : NodeId) : Bool :=
  s.activeEdges.any fun e =>
    e.srcNodeId == nid && dependsOn.contains e.kind && !dstDone s doneKind e.dstNodeId

def readyIds (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) : List NodeId :=
  (distinctIds ((s.unclaimedNodes allOf noneOf now defaultLimit).map (·.nodeId))).filter
    fun nid => !nodeBlocked s dependsOn doneKind nid

def readyNodes (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) (limit : Nat) : List NodeRow :=
  if dependsOn.isEmpty then s.unclaimedNodes allOf noneOf now limit
  else ((readyIds s allOf noneOf dependsOn doneKind now).take limit).flatMap s.nodeById

def exitHelpLines : List String :=
  ["0 ok", "2 usage", "3 not found", "4 conflict", "5 invariant", "6 storage"]

def globalFlagLines : List String :=
  [ "--db <path> default .flygraph/flygraph.db"
  , "--now <i64>"
  , "--format text|json default json"
  , "--help"
  , "-h"
  , "--version"
  , "-V"
  , "help" ]

def rootHelpLines : List String :=
  [ "flygraph"
  , "init"
  , "ready"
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
  , "node ready"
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
      "unclaimed", "ready", "history <node_id>"]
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
  | "node", "ready" => "node ready"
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
  | "node", "get" => ["--view rows|nodes default rows"]
  | "node", "list" =>
    ["--all-of <kind>", "--none-of <kind>", "--limit <nat> default 4294967295",
      "--view rows|nodes default rows"]
  | "node", "unclaimed" =>
    ["--all-of <kind>", "--none-of <kind>", "--limit <nat> default 4294967295",
      "--view rows|nodes default rows"]
  | "node", "ready" =>
    ["--depends-on <edge_kind>", "--done-kind <kind>", "--all-of <kind>", "--none-of <kind>",
      "--limit <nat> default 4294967295", "--view rows|nodes default rows"]
  | "edge", "list" => ["--from <node_id>", "--to <node_id>"]
  | "claim", "acquire" =>
    ["--ttl <i64>", "--expires-at <i64>", "--claim-id <uuid>",
      "exactly one of --ttl <i64> or --expires-at <i64> is required"]
  | "claim", "transfer" =>
    ["--ttl <i64>", "--expires-at <i64>", "--claim-id <uuid>",
      "exactly one of --ttl <i64> or --expires-at <i64> is required"]
  | "event", "list" =>
    ["--after <nat> default 0", "--limit <nat> default 4294967295"]
  | _, _ => []

def helpText : HelpTopic → String
  | .root => joinLines rootHelpLines
  | .space s => joinLines (spaceHelpLines s)
  | .leaf s a =>
    joinLines ([leafUsageLine s a] ++ leafFlagLines s a ++ globalFlagLines ++ exitHelpLines)

def versionText : String :=
  "flygraph 0.2.0"

def renderWriteOk (fmt : OutputFormat) (eid : EventId) : String :=
  match fmt with
  | .text => toString eid
  | .json => "{\"event_id\":" ++ toString eid ++ "}"

def renderClaimWriteOk (fmt : OutputFormat) (eid : EventId) (claimId : ClaimId) : String :=
  match fmt with
  | .text => toString eid ++ " " ++ claimId
  | .json =>
    "{\"event_id\":" ++ toString eid ++ ",\"claim_id\":" ++ jsonEscape claimId ++ "}"

def flagTakesValue (name : String) : Bool :=
  isKnownFlag name

def requestedFormatFuel : Nat → OutputFormat → List String → OutputFormat
  | 0, fmt, _ => fmt
  | _ + 1, fmt, [] => fmt
  | n + 1, fmt, tok :: rest =>
    let (name, eqv) := splitEqFlag tok
    if name == "--format" then
      match eqv with
      | some "text" => requestedFormatFuel n .text rest
      | some "json" => requestedFormatFuel n .json rest
      | some _ => requestedFormatFuel n fmt rest
      | none =>
        match rest with
        | "text" :: more => requestedFormatFuel n .text more
        | "json" :: more => requestedFormatFuel n .json more
        | _ => requestedFormatFuel n fmt rest
    else if eqv.isSome then requestedFormatFuel n fmt rest
    else if flagTakesValue name then
      match rest with
      | _ :: more => requestedFormatFuel n fmt more
      | [] => fmt
    else requestedFormatFuel n fmt rest

def requestedFormatGo (fmt : OutputFormat) (argv : List String) : OutputFormat :=
  requestedFormatFuel argv.length fmt argv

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
  | .nodeGet nid u =>
    renderNodes fmt u.view (s.nodeById nid)
  | .nodeList allOf noneOf limit u =>
    let rows :=
      if allOf.isEmpty && noneOf.isEmpty && limit == defaultLimit then s.activeNodes
      else s.nodesByKinds allOf noneOf limit
    renderNodes fmt u.view rows
  | .nodeUnclaimed allOf noneOf limit u =>
    renderNodes fmt u.view (s.unclaimedNodes allOf noneOf now limit)
  | .nodeReady allOf noneOf dependsOn doneKind limit u =>
    renderNodes fmt u.view (readyNodes s allOf noneOf dependsOn doneKind now limit)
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
  | .error r =>
    (st, errOut (requestedFormat env.argv) .usageError ("USAGE: " ++ usageMessage r))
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

theorem parseCommand_names (space action : String) (rest : List String) (raw0 : RawFlags)
    (cmd : CliCmd) (h : parseCommand space action rest raw0 = some cmd) :
    cmd.spaceName = space ∧ cmd.actionName = action := by
  unfold parseCommand at h
  cases hp : parsedFor space action (takePositionals rest).1 (takePositionals rest).2 raw0 with
  | none =>
    rw [hp] at h
    cases h
  | some cmd' =>
    rw [hp] at h
    simp at h
    rcases h with ⟨⟨hs, ha⟩, rfl⟩
    exact ⟨hs, ha⟩

theorem parseMain_command_only (argv : List String) (p : Parsed)
    (h : parseMain argv = some p) : ∃ cmd, p = .command cmd := by
  unfold parseMain at h
  cases hf : parseFlagList (takeGlobalTokens argv).1 emptyRaw with
  | none =>
    simp [hf] at h
  | some raw0 =>
    simp [hf] at h
    cases hr : (takeGlobalTokens argv).2 with
    | nil =>
      simp [hr] at h
    | cons tok rest =>
      cases rest with
      | nil =>
        simp [hr] at h
        by_cases hi : tok = "init"
        · subst hi
          cases hs : parseStore "init" (takePositionals []).1 (takePositionals []).2 raw0 with
          | none =>
            simp [hs] at h
          | some cmd =>
            simp [hs] at h
            cases h
            exact ⟨cmd, rfl⟩
        · by_cases hrdy : tok = "ready"
          · subst hrdy
            cases hs : parseNode "ready" (takePositionals []).1 (takePositionals []).2 raw0 with
            | none =>
              simp [hs] at h
            | some cmd =>
              simp [hs] at h
              cases h
              exact ⟨cmd, rfl⟩
          · simp [hi, hrdy] at h
      | cons action more =>
        simp [hr] at h
        by_cases hi : tok = "init"
        · subst hi
          cases hs : parseStore "init" (takePositionals (action :: more)).1
              (takePositionals (action :: more)).2 raw0 with
          | none =>
            simp [hs] at h
          | some cmd =>
            simp [hs] at h
            cases h
            exact ⟨cmd, rfl⟩
        · by_cases hrdy : tok = "ready"
          · subst hrdy
            cases hs : parseNode "ready" (takePositionals (action :: more)).1
                (takePositionals (action :: more)).2 raw0 with
            | none =>
              simp [hs] at h
            | some cmd =>
              simp [hs] at h
              cases h
              exact ⟨cmd, rfl⟩
          · cases hc : parseCommand tok action more raw0 with
            | none =>
              simp [hc] at h
            | some cmd =>
              simp [hc] at h
              cases h
              exact ⟨cmd, rfl⟩

theorem parseMain_not_help (argv : List String) (topic : HelpTopic) :
    parseMain argv ≠ some (.help topic) := by
  intro h
  rcases parseMain_command_only argv (.help topic) h with ⟨cmd, hp⟩
  cases hp

theorem parseArgsOk_help_root (argv : List String)
    (h : parseArgsOk argv = some (.help .root)) : parseHelp argv = some .root := by
  unfold parseArgsOk at h
  cases hh : parseHelp argv with
  | some topic =>
    simp [hh] at h
    cases topic with
    | root =>
      rfl
    | space s =>
      cases h
    | leaf s a =>
      cases h
  | none =>
    simp [hh] at h
    by_cases hv : argv = ["--version"] ∨ argv = ["-V"]
    · simp [hv] at h
    · simp [hv] at h
      exact (parseMain_not_help argv .root h).elim

theorem parseArgs_help (argv : List String) :
    parseArgs argv = .ok (.help .root) ↔ parseHelp argv = some .root := by
  constructor
  · intro h
    have hok : parseArgsOk argv = some (.help .root) := by
      unfold parseArgs at h
      cases hp : parseArgsOk argv with
      | none =>
        simp [hp] at h
      | some p =>
        simp [hp] at h
        cases h
        rfl
    exact parseArgsOk_help_root argv hok
  · intro h
    simp [parseArgs, parseArgsOk, h]

theorem parseArgs_version (argv : List String) :
    parseArgs argv = .ok .version ↔
      parseHelp argv = none ∧ (argv = ["--version"] ∨ argv = ["-V"]) := by
  constructor
  · intro h
    have hok : parseArgsOk argv = some .version := by
      unfold parseArgs at h
      cases hp : parseArgsOk argv with
      | none =>
        simp [hp] at h
      | some p =>
        simp [hp] at h
        cases h
        rfl
    unfold parseArgsOk at hok
    cases hh : parseHelp argv with
    | some topic =>
      rw [hh] at hok
      cases hok
    | none =>
      rw [hh] at hok
      by_cases hv : argv = ["--version"] ∨ argv = ["-V"]
      · exact ⟨rfl, hv⟩
      · simp [hv] at hok
        cases hp : parseMain argv with
        | none =>
          simp [hp] at hok
        | some p =>
          simp [hp] at hok
          cases p with
          | help topic =>
            cases hok
          | version =>
            cases hok
            rcases parseMain_command_only argv .version hp with ⟨cmd, hc⟩
            cases hc
          | command cmd =>
            cases hok
  · intro h
    rcases h with ⟨hh, hv⟩
    simp [parseArgs, parseArgsOk, hh, hv]

theorem parse_requires_space_then_action (argv : List String) (p : Parsed)
    (h : parseArgs argv = .ok p) :
    match p with
    | .help topic => parseHelp argv = some topic
    | .version => parseHelp argv = none ∧ (argv = ["--version"] ∨ argv = ["-V"])
    | .command cmd =>
      parseHelp argv = none ∧ argv ≠ ["--version"] ∧ argv ≠ ["-V"] ∧
        parseMain argv = some (.command cmd) := by
  have hok : parseArgsOk argv = some p := by
    unfold parseArgs at h
    cases hp : parseArgsOk argv with
    | none =>
      simp [hp] at h
    | some p' =>
      simp [hp] at h
      cases h
      rfl
  cases p with
  | help topic =>
    dsimp
    unfold parseArgsOk at hok
    cases hh : parseHelp argv with
    | some topic' =>
      simp [hh] at hok
      cases hok
      rfl
    | none =>
      simp [hh] at hok
      by_cases hv : argv = ["--version"] ∨ argv = ["-V"]
      · simp [hv] at hok
      · simp [hv] at hok
        exact (parseMain_not_help argv topic hok).elim
  | version =>
    exact (parseArgs_version argv).mp h
  | command cmd =>
    dsimp
    unfold parseArgsOk at hok
    cases hh : parseHelp argv with
    | some topic =>
      simp [hh] at hok
    | none =>
      simp [hh] at hok
      by_cases hv : argv = ["--version"] ∨ argv = ["-V"]
      · simp [hv] at hok
      · simp [hv] at hok
        refine ⟨rfl, ?_, ?_, hok⟩
        · intro heq
          exact hv (Or.inl heq)
        · intro heq
          exact hv (Or.inr heq)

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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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
  | nodeReady a n d k l u =>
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

theorem parse_error_is_usage (st : CliState) (env : CliEnv) (r : UsageReason)
    (h : parseArgs env.argv = .error r) :
    (stepCli st env).2.exitCode = .usageError ∧ (stepCli st env).1 = st := by
  simp [stepCli, h, errOut]

theorem usageMessage_nonempty (r : UsageReason) : usageMessage r ≠ "" := by
  cases r <;> simp [usageMessage]

theorem parse_error_stream_contract (st : CliState) (env : CliEnv) (r : UsageReason)
    (h : parseArgs env.argv = .error r) :
    (stepCli st env).2.exitCode = .usageError ∧
      (stepCli st env).2.stdout = none ∧
      (stepCli st env).2.stderr =
        some (terminate (renderError (requestedFormat env.argv) .usageError
          ("USAGE: " ++ usageMessage r))) := by
  simp [stepCli, h, errOut]

theorem helpWalk_flag_head_none (flag : String) (xs : List String)
    (hflag : isFlag flag = true) (hhelp : isHelpFlag flag = false)
    (hver : isVersionFlag flag = false)
    (hglob : isGlobalName (splitEqFlag flag).1 = false) :
    helpWalk (flag :: xs) 0 [] emptyRaw = none := by
  unfold helpWalk
  simp [hhelp, hver, hglob, hflag]

theorem parseHelp_leading_flag (flag : String) (xs : List String)
    (hflag : isFlag flag = true) (hhelp : isHelpFlag flag = false)
    (hver : isVersionFlag flag = false)
    (hglob : isGlobalName (splitEqFlag flag).1 = false) :
    parseHelp (flag :: xs) = none := by
  have hw := helpWalk_flag_head_none flag xs hflag hhelp hver hglob
  simp [parseHelp, hw]

theorem flag_ne_init (flag : String) (hflag : isFlag flag = true) : flag ≠ "init" := by
  intro h
  subst h
  simp [isFlag] at hflag

theorem flag_ne_ready (flag : String) (hflag : isFlag flag = true) : flag ≠ "ready" := by
  intro h
  subst h
  simp [isFlag] at hflag

theorem flag_not_help_space (flag : String) (hflag : isFlag flag = true) :
    isHelpSpace flag = false := by
  unfold isHelpSpace
  simp
  refine ⟨⟨⟨⟨⟨?_, ?_⟩, ?_⟩, ?_⟩, ?_⟩, ?_⟩
  all_goals
    intro h
    subst h
    simp [isFlag] at hflag

theorem parsedFor_flag_none (flag action : String) (pos flags : List String) (raw0 : RawFlags)
    (hflag : isFlag flag = true) :
    parsedFor flag action pos flags raw0 = none := by
  have hs := flag_not_help_space flag hflag
  simp [isHelpSpace] at hs
  rcases hs with ⟨⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩, h6⟩
  unfold parsedFor
  split <;> rename_i heq <;> simp_all

theorem parseMain_leading_nonglobal (flag : String) (xs : List String)
    (hflag : isFlag flag = true)
    (hglob : isGlobalName (splitEqFlag flag).1 = false) :
    parseMain (flag :: xs) = none := by
  have hlead : takeGlobalTokens (flag :: xs) = ([], flag :: xs) := by
    unfold takeGlobalTokens
    simp [hglob]
  have hi := flag_ne_init flag hflag
  have hrdy := flag_ne_ready flag hflag
  unfold parseMain
  simp [hlead, parseFlagList]
  cases xs with
  | nil =>
    simp [hi, hrdy]
  | cons a rest =>
    cases rest with
    | nil =>
      have hp := parsedFor_flag_none flag a (takePositionals []).1
        (takePositionals []).2 emptyRaw hflag
      simp [parseCommand, hp]
    | cons b more =>
      have hp := parsedFor_flag_none flag a (takePositionals (b :: more)).1
        (takePositionals (b :: more)).2 emptyRaw hflag
      simp [parseCommand, hp]

theorem leading_flag_usage (st : CliState) (env : CliEnv) (flag : String)
    (hflag : isFlag flag = true) (hne : env.argv.head? = some flag)
    (hhelp : isHelpFlag flag = false) (hver : isVersionFlag flag = false)
    (hglob : isGlobalName (splitEqFlag flag).1 = false) :
    (stepCli st env).2.exitCode = .usageError := by
  cases hargv : env.argv with
  | nil =>
    simp [hargv] at hne
  | cons x xs =>
    have hx : x = flag := by
      simpa [hargv] using hne
    subst hx
    have hph : parseHelp (x :: xs) = none :=
      parseHelp_leading_flag x xs hflag hhelp hver hglob
    have hv : ¬(x :: xs = ["--version"] ∨ x :: xs = ["-V"]) := by
      intro h
      cases h with
      | inl h =>
        cases h
        simp [isVersionFlag] at hver
      | inr h =>
        cases h
        simp [isFlag] at hflag
    have hmain : parseMain (x :: xs) = none :=
      parseMain_leading_nonglobal x xs hflag hglob
    have hnone : parseArgsOk (x :: xs) = none := by
      unfold parseArgsOk
      simp [hph, hmain]
      constructor
      · intro hx
        subst hx
        simp [isVersionFlag] at hver
      · intro hx
        subst hx
        simp [isFlag] at hflag
    have hparse : parseArgs (x :: xs) = .error (diagnoseUsage (x :: xs)) := by
      simp [parseArgs, hnone]
    simp [stepCli, hargv, hparse, errOut]

theorem duplicate_db_usage (raw : RawFlags) (v1 v2 : String) (more : List String)
    (h : raw.db = some v1) :
    parseFlagList ("--db" :: v2 :: more) raw = none := by
  have hs : splitEqFlag "--db" = ("--db", none) := by
    simp [splitEqFlag, splitEqGo]
  simp [parseFlagList, hs, applyFlag, h, setOnce]

theorem unknown_flag_rejected (raw : RawFlags) :
    parseFlagList ["--nope"] raw = none := by
  have hs : splitEqFlag "--nope" = ("--nope", none) := by
    simp [splitEqFlag, splitEqGo]
  simp [parseFlagList, hs]

theorem exclusive_from_to_rejected (a b : String)
    (ha : isFlag a = false) (hb : isFlag b = false) :
    parseEdge "list" [] ["--from", a, "--to", b] emptyRaw = none := by
  unfold parseEdge
  have hflags : parseFlagList ["--from", a, "--to", b] emptyRaw =
      some { emptyRaw with fromNode := some a, toNode := some b } := by
    have hf : splitEqFlag "--from" = ("--from", none) := by
      simp [splitEqFlag, splitEqGo]
    have ht : splitEqFlag "--to" = ("--to", none) := by
      simp [splitEqFlag, splitEqGo]
    unfold parseFlagList
    simp [hf, applyFlag, ha, emptyRaw, setOnce]
    unfold parseFlagList
    simp [ht, applyFlag, hb, setOnce]
    rfl
  simp [hflags]

theorem expiry_both_rejected (raw : RawFlags) (t : Timestamp) (d : Int)
    (hex : raw.expiresAt = some t) (httl : raw.ttl = some d) :
    expiryOf raw = none := by
  simp [expiryOf, hex, httl]

theorem parse_failure_usage (st : CliState) (env : CliEnv) (r : UsageReason)
    (h : parseArgs env.argv = .error r) :
    (stepCli st env).2.exitCode = .usageError := by
  simp [stepCli, h, errOut]

theorem invalid_positional_claim_retire (st : CliState) (env : CliEnv)
    (hargv : env.argv = ["claim", "retire", "not-a-uuid"]) :
    (stepCli st env).2.exitCode = .usageError := by
  have hbad : isUuid "not-a-uuid" = false := by
    decide
  have hnone : parseArgsOk env.argv = none := by
    rw [hargv]
    simp [parseArgsOk, parseHelp, helpWalk, isHelpFlag, isVersionFlag, parseMain, takeGlobalTokens,
      splitEqFlag, isGlobalName, parseFlagList, parseCommand, parsedFor, parseClaim,
      takePositionals, isFlag, emptyRaw, hbad]
  have hparse : parseArgs env.argv = .error (diagnoseUsage env.argv) := by
    simp [parseArgs, hnone]
  exact parse_failure_usage st env _ hparse

theorem invalid_positional_claim_transfer (st : CliState) (env : CliEnv)
    (hargv : env.argv = ["claim", "transfer", "not-a-uuid", "holder"]) :
    (stepCli st env).2.exitCode = .usageError := by
  have hbad : isUuid "not-a-uuid" = false := by
    decide
  have hnone : parseArgsOk env.argv = none := by
    rw [hargv]
    simp [parseArgsOk, parseHelp, helpWalk, isHelpFlag, isVersionFlag, parseMain, takeGlobalTokens,
      splitEqFlag, isGlobalName, parseFlagList, parseCommand, parsedFor, parseClaim,
      takePositionals, isFlag, emptyRaw, hbad]
  have hparse : parseArgs env.argv = .error (diagnoseUsage env.argv) := by
    simp [parseArgs, hnone]
  exact parse_failure_usage st env _ hparse

theorem duplicate_global_flag_rejected :
    parseArgsOk ["--db", "a", "store", "clock", "--db", "b"] = none := by
  simp [parseArgsOk, parseHelp, helpWalk, isHelpFlag, isVersionFlag, parseMain, takeGlobalTokens,
    splitEqFlag, splitEqGo, isGlobalName, parseFlagList, applyFlag, setOnce, emptyRaw, parseCommand,
    parsedFor, parseStore, takePositionals, isFlag]

theorem flag_equals_equiv :
    parseArgsOk ["store", "clock", "--db=graph.db"] =
      parseArgsOk ["store", "clock", "--db", "graph.db"] := by
  simp [parseArgsOk, parseHelp, helpWalk, isHelpFlag, isVersionFlag, parseMain, takeGlobalTokens,
    splitEqFlag, splitEqGo, isGlobalName, parseFlagList, applyFlag, setOnce, emptyRaw, parseCommand,
    parsedFor, parseStore, takePositionals, isFlag, noCommandFlags, utilityOf]

theorem stepCli_store_error_exit (e : StoreError) :
    (exitOfStoreError e).toNat = 3 ∨ (exitOfStoreError e).toNat = 4 ∨
      (exitOfStoreError e).toNat = 5 ∨ (exitOfStoreError e).toNat = 6 :=
  storeError_exit_bijection.1 e

theorem ready_empty_dependsOn (s : GraphState) (allOf noneOf doneKind : List Kind)
    (now : Timestamp) (limit : Nat) :
    readyNodes s allOf noneOf [] doneKind now limit =
      s.unclaimedNodes allOf noneOf now limit := by
  simp [readyNodes]

theorem mem_readyIds (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) (nid : NodeId) :
    nid ∈ readyIds s allOf noneOf dependsOn doneKind now ↔
      nid ∈ distinctIds ((s.unclaimedNodes allOf noneOf now defaultLimit).map (·.nodeId)) ∧
        nodeBlocked s dependsOn doneKind nid = false := by
  simp [readyIds, List.mem_filter]

theorem dependsOn_nonempty_isEmpty (dependsOn : List Kind) (hne : dependsOn ≠ []) :
    dependsOn.isEmpty = false := by
  cases dependsOn with
  | nil => exact (hne rfl).elim
  | cons _ _ => rfl

theorem mem_readyNodes_nonempty (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) (limit : Nat) (hne : dependsOn ≠ []) (r : NodeRow) :
    r ∈ readyNodes s allOf noneOf dependsOn doneKind now limit ↔
      r ∈ s.activeNodes ∧
        r.nodeId ∈ (readyIds s allOf noneOf dependsOn doneKind now).take limit := by
  have hempty := dependsOn_nonempty_isEmpty dependsOn hne
  simp only [readyNodes, hempty]
  simp [List.mem_flatMap]
  constructor
  · intro h
    obtain ⟨nid, hn, hr⟩ := h
    have hx := (nodeById_exact s nid r).mp hr
    exact ⟨hx.1, hx.2 ▸ hn⟩
  · intro h
    exact ⟨r.nodeId, h.2, (nodeById_exact s r.nodeId r).mpr ⟨h.1, rfl⟩⟩

theorem mem_distinctIds_map_nodeId (rows : List NodeRow) (nid : NodeId)
    (h : nid ∈ distinctIds (rows.map (·.nodeId))) :
    ∃ r, r ∈ rows ∧ r.nodeId = nid := by
  induction rows with
  | nil =>
    simp [distinctIds] at h
  | cons x xs ih =>
    simp [distinctIds] at h
    cases h with
    | inl hx =>
      exact ⟨x, List.mem_cons_self, hx.symm⟩
    | inr hxs =>
      have ⟨r, hr, hid⟩ := ih hxs.1
      exact ⟨r, List.mem_cons_of_mem _ hr, hid⟩

theorem unclaimed_row_of_id (s : GraphState) (allOf noneOf : List Kind) (now : Timestamp)
    (nid : NodeId)
    (h : nid ∈ distinctIds ((s.unclaimedNodes allOf noneOf now defaultLimit).map (·.nodeId))) :
    ∃ r, r ∈ s.unclaimedNodes allOf noneOf now defaultLimit ∧ r.nodeId = nid :=
  mem_distinctIds_map_nodeId _ nid h

theorem ready_subset_unclaimed (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) (limit : Nat) (hlim : limit ≤ defaultLimit) (r : NodeRow)
    (h : r ∈ readyNodes s allOf noneOf dependsOn doneKind now limit) :
    r ∈ s.unclaimedNodes allOf noneOf now defaultLimit := by
  by_cases hempty : dependsOn = []
  · subst hempty
    have hr : r ∈ s.unclaimedNodes allOf noneOf now limit := by
      simpa [readyNodes] using h
    exact unclaimedNodes_limit_mono s allOf noneOf now limit defaultLimit hlim r hr
  · have hmemr := (mem_readyNodes_nonempty s allOf noneOf dependsOn doneKind now limit hempty r).mp h
    have ha := hmemr.1
    have hid := hmemr.2
    have hmem := List.mem_of_mem_take hid
    have hdist := ((mem_readyIds s allOf noneOf dependsOn doneKind now r.nodeId).mp hmem).1
    have ⟨row, hrow, hidrow⟩ := unclaimed_row_of_id s allOf noneOf now r.nodeId hdist
    exact unclaimedNodes_whole_nodes s allOf noneOf now defaultLimit row r hrow ha hidrow.symm

theorem ready_sound (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) (limit : Nat) (hlim : limit ≤ defaultLimit) (r : NodeRow)
    (h : r ∈ readyNodes s allOf noneOf dependsOn doneKind now limit) :
    r ∈ s.activeNodes ∧ s.matchesKinds allOf noneOf r.nodeId = true ∧
      s.leaseOn r.nodeId now = none ∧
        (dependsOn = [] ∨ nodeBlocked s dependsOn doneKind r.nodeId = false) := by
  have hu := ready_subset_unclaimed s allOf noneOf dependsOn doneKind now limit hlim r h
  have hsnd := unclaimedNodes_sound s allOf noneOf now defaultLimit r hu
  refine ⟨hsnd.1, hsnd.2.1, hsnd.2.2, ?_⟩
  by_cases hempty : dependsOn = []
  · exact Or.inl hempty
  · have hmemr := (mem_readyNodes_nonempty s allOf noneOf dependsOn doneKind now limit hempty r).mp h
    have hmem := List.mem_of_mem_take hmemr.2
    have hb := ((mem_readyIds s allOf noneOf dependsOn doneKind now r.nodeId).mp hmem).2
    exact Or.inr hb

theorem distinctIds_length_le_cli (l : List NodeId) : (distinctIds l).length ≤ l.length := by
  induction l with
  | nil =>
    simp [distinctIds]
  | cons x xs ih =>
    simp [distinctIds]
    exact Nat.le_trans (List.length_filter_le _ _) ih

theorem mem_distinctIds_cli (l : List NodeId) (a : NodeId) : a ∈ distinctIds l ↔ a ∈ l := by
  induction l with
  | nil =>
    simp [distinctIds]
  | cons x xs ih =>
    simp [distinctIds, ih]
    constructor
    · intro h
      cases h with
      | inl hx => exact Or.inl hx
      | inr hf => exact Or.inr hf.1
    · intro h
      cases h with
      | inl hx => exact Or.inl hx
      | inr hx =>
        by_cases heq : a = x
        · exact Or.inl heq
        · exact Or.inr ⟨hx, by simp [heq]⟩

theorem readyIds_length_le_nodes (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) :
    (readyIds s allOf noneOf dependsOn doneKind now).length ≤ s.nodes.length := by
  have hf : (readyIds s allOf noneOf dependsOn doneKind now).length ≤
      (distinctIds ((s.unclaimedNodes allOf noneOf now defaultLimit).map (·.nodeId))).length :=
    List.length_filter_le _ _
  have hids := unclaimedNodes_ids s allOf noneOf now defaultLimit
  have htakeLen : ∀ (n : Nat) (xs : List NodeId), (xs.take n).length ≤ xs.length := by
    intro n xs
    induction xs generalizing n with
    | nil =>
      simp
    | cons x rest ih =>
      cases n with
      | zero =>
        simp
      | succ m =>
        rw [List.take_succ_cons, List.length_cons, List.length_cons]
        exact Nat.succ_le_succ (ih m)
  have htake := htakeLen defaultLimit
    ((distinctIds (s.nodes.reverse.map (·.nodeId))).filter fun nid =>
      s.nodeActive nid && s.matchesKinds allOf noneOf nid && !s.nodeHasActiveClaim nid now)
  have hfilt := List.length_filter_le
    (fun nid => s.nodeActive nid && s.matchesKinds allOf noneOf nid && !s.nodeHasActiveClaim nid now)
    (distinctIds (s.nodes.reverse.map (·.nodeId)))
  have hdist := distinctIds_length_le_cli (s.nodes.reverse.map (·.nodeId))
  have hmap : (s.nodes.reverse.map (·.nodeId)).length = s.nodes.length := by
    simp
  rw [hids] at hf
  have hlen : (distinctIds (s.nodes.reverse.map (·.nodeId))).length ≤ s.nodes.length := by
    simpa [hmap] using hdist
  exact Nat.le_trans hf (Nat.le_trans htake (Nat.le_trans hfilt hlen))

theorem ready_complete (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) (limit : Nat) (hl : s.nodes.length ≤ limit)
    (hlim : limit ≤ defaultLimit) (r : NodeRow) (ha : r ∈ s.activeNodes)
    (hm : s.matchesKinds allOf noneOf r.nodeId = true) (hn : s.leaseOn r.nodeId now = none)
    (hb : dependsOn = [] ∨ nodeBlocked s dependsOn doneKind r.nodeId = false) :
    r ∈ readyNodes s allOf noneOf dependsOn doneKind now limit := by
  have hu : r ∈ s.unclaimedNodes allOf noneOf now limit :=
    unclaimedNodes_complete s allOf noneOf now limit hl r ha hm hn
  by_cases hempty : dependsOn = []
  · subst hempty
    simpa [readyNodes] using hu
  · have hb' : nodeBlocked s dependsOn doneKind r.nodeId = false := by
      cases hb with
      | inl h => exact (hempty h).elim
      | inr h => exact h
    have hudef : r ∈ s.unclaimedNodes allOf noneOf now defaultLimit :=
      unclaimedNodes_limit_mono s allOf noneOf now limit defaultLimit hlim r hu
    have hdist : r.nodeId ∈
        distinctIds ((s.unclaimedNodes allOf noneOf now defaultLimit).map (·.nodeId)) :=
      (mem_distinctIds_cli _ r.nodeId).mpr (List.mem_map.mpr ⟨r, hudef, rfl⟩)
    have hready : r.nodeId ∈ readyIds s allOf noneOf dependsOn doneKind now :=
      (mem_readyIds s allOf noneOf dependsOn doneKind now r.nodeId).mpr ⟨hdist, hb'⟩
    have hlen : (readyIds s allOf noneOf dependsOn doneKind now).length ≤ limit :=
      Nat.le_trans (readyIds_length_le_nodes s allOf noneOf dependsOn doneKind now) hl
    exact (mem_readyNodes_nonempty s allOf noneOf dependsOn doneKind now limit hempty r).mpr
      ⟨ha, by rw [List.take_of_length_le hlen]; exact hready⟩

theorem ready_whole_nodes (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) (limit : Nat) (r a : NodeRow)
    (hr : r ∈ readyNodes s allOf noneOf dependsOn doneKind now limit)
    (ha : a ∈ s.activeNodes) (hid : a.nodeId = r.nodeId) :
    a ∈ readyNodes s allOf noneOf dependsOn doneKind now limit := by
  by_cases hempty : dependsOn = []
  · subst hempty
    have hr' : r ∈ s.unclaimedNodes allOf noneOf now limit := by
      simpa [readyNodes] using hr
    have := unclaimedNodes_whole_nodes s allOf noneOf now limit r a hr' ha hid
    simpa [readyNodes] using this
  · have hmemr := (mem_readyNodes_nonempty s allOf noneOf dependsOn doneKind now limit hempty r).mp hr
    exact (mem_readyNodes_nonempty s allOf noneOf dependsOn doneKind now limit hempty a).mpr
      ⟨ha, hid ▸ hmemr.2⟩

theorem ready_limit_prefix (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) (m n : Nat) (hmn : m ≤ n) :
    readyNodes s allOf noneOf dependsOn doneKind now m <+:
      readyNodes s allOf noneOf dependsOn doneKind now n := by
  by_cases hempty : dependsOn = []
  · subst hempty
    simpa [readyNodes] using unclaimedNodes_limit_prefix s allOf noneOf now m n hmn
  · have hempty' := dependsOn_nonempty_isEmpty dependsOn hempty
    simp [readyNodes, hempty']
    have ⟨rest, hrest⟩ := List.take_prefix_take_left
      (l := readyIds s allOf noneOf dependsOn doneKind now) hmn
    exact ⟨rest.flatMap s.nodeById, by rw [← hrest, List.flatMap_append]⟩

theorem distinctIds_nodup_cli (l : List NodeId) : (distinctIds l).Nodup := by
  induction l with
  | nil =>
    simp [distinctIds]
  | cons x xs ih =>
    simp [distinctIds, List.nodup_cons]
    exact ih.filter _

theorem readyIds_nodup (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) : (readyIds s allOf noneOf dependsOn doneKind now).Nodup :=
  (distinctIds_nodup_cli _).filter _

theorem map_nodeId_of_all (nid : NodeId) (rows : List NodeRow)
    (h : ∀ r ∈ rows, r.nodeId = nid) :
    rows.map (·.nodeId) = List.replicate rows.length nid := by
  induction rows with
  | nil =>
    simp
  | cons r rs ih =>
    have hr : r.nodeId = nid := h r (List.mem_cons.mpr (Or.inl rfl))
    have hs : ∀ q ∈ rs, q.nodeId = nid := fun q hq => h q (List.mem_cons.mpr (Or.inr hq))
    rw [List.map_cons, hr, ih hs, List.length_cons, List.replicate_succ]

theorem map_nodeId_nodeById (s : GraphState) (nid : NodeId) :
    (s.nodeById nid).map (·.nodeId) = List.replicate (s.nodeById nid).length nid :=
  map_nodeId_of_all nid _ fun r hr => ((nodeById_exact s nid r).mp hr).2

theorem filter_ne_distinctIds (nid : NodeId) (rest : List NodeId) (hnot : nid ∉ rest) :
    (distinctIds rest).filter (fun y => y != nid) = distinctIds rest := by
  apply List.filter_eq_self.mpr
  intro y hy
  simp
  intro heq
  subst heq
  exact hnot ((mem_distinctIds_cli rest y).mp hy)

theorem distinctIds_replicate_append (nid : NodeId) (n : Nat) (rest : List NodeId)
    (hpos : 0 < n) (hnot : nid ∉ rest) :
    distinctIds (List.replicate n nid ++ rest) = nid :: distinctIds rest := by
  induction n with
  | zero =>
    cases hpos
  | succ k ih =>
    cases k with
    | zero =>
      simp [List.replicate, distinctIds, filter_ne_distinctIds nid rest hnot]
    | succ k' =>
      have hk : 0 < k' + 1 := Nat.succ_pos _
      have hrec := ih hk
      rw [List.replicate_succ, List.cons_append, distinctIds, hrec]
      simp [filter_ne_distinctIds nid rest hnot]

theorem distinctIds_nodeById_flatMap (s : GraphState) (ids : List NodeId) (hn : ids.Nodup)
    (hf : ∀ a ∈ ids, s.nodeById a ≠ []) :
    distinctIds ((ids.flatMap s.nodeById).map (·.nodeId)) = ids := by
  induction ids with
  | nil =>
    simp [distinctIds]
  | cons a rest ih =>
    have hnd := List.nodup_cons.mp hn
    have hne := hf a (List.mem_cons.mpr (Or.inl rfl))
    have hlen : 0 < (s.nodeById a).length := Nat.pos_of_ne_zero (fun h0 => hne (List.eq_nil_of_length_eq_zero h0))
    have hnot : a ∉ (rest.flatMap s.nodeById).map (·.nodeId) := by
      intro hmem
      obtain ⟨r, hr, hid⟩ := List.mem_map.mp hmem
      obtain ⟨b, hb, hrb⟩ := List.mem_flatMap.mp hr
      have := ((nodeById_exact s b r).mp hrb).2
      exact hnd.1 (by
        have hab : a = b := (hid.symm.trans this)
        exact hab ▸ hb)
    rw [List.flatMap_cons, List.map_append, map_nodeId_nodeById]
    have := distinctIds_replicate_append a (s.nodeById a).length
      ((rest.flatMap s.nodeById).map (·.nodeId)) hlen hnot
    rw [this]
    have hrest : ∀ b ∈ rest, s.nodeById b ≠ [] := fun b hb => hf b (List.mem_cons_of_mem _ hb)
    simp [ih hnd.2 hrest]

theorem ready_limit_count (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (now : Timestamp) (limit : Nat) :
    (distinctIds ((readyNodes s allOf noneOf dependsOn doneKind now limit).map (·.nodeId))).length ≤
      limit := by
  by_cases hempty : dependsOn = []
  · subst hempty
    simpa [readyNodes] using unclaimedNodes_limit_count s allOf noneOf now limit
  · have hempty' := dependsOn_nonempty_isEmpty dependsOn hempty
    simp [readyNodes, hempty']
    have hf : ∀ a ∈ (readyIds s allOf noneOf dependsOn doneKind now).take limit,
        s.nodeById a ≠ [] := by
      intro a ha
      have hmem : a ∈ readyIds s allOf noneOf dependsOn doneKind now := List.mem_of_mem_take ha
      have hdist := ((mem_readyIds s allOf noneOf dependsOn doneKind now a).mp hmem).1
      have ⟨row, hrow, hid⟩ := unclaimed_row_of_id s allOf noneOf now a hdist
      have hact := (unclaimedNodes_sound s allOf noneOf now defaultLimit row hrow).1
      have := nodeById_ne_nil s row.nodeId (activeNodes_nodeActive s row hact)
      simpa [hid] using this
    have hids := distinctIds_nodeById_flatMap s
      ((readyIds s allOf noneOf dependsOn doneKind now).take limit)
      ((readyIds_nodup s allOf noneOf dependsOn doneKind now).sublist (List.take_sublist _ _)) hf
    rw [hids]
    exact List.length_take_le limit _

theorem ready_claimable (s : GraphState) (allOf noneOf dependsOn doneKind : List Kind)
    (t now : Timestamp) (limit : Nat) (hlim : limit ≤ defaultLimit) (r : NodeRow)
    (holder : String) (exp : Timestamp) (cid : ClaimId)
    (ht : t ≤ maxTs s.lastRecordedAt now)
    (hr : r ∈ readyNodes s allOf noneOf dependsOn doneKind t limit)
    (hfresh : s.claimExists cid = false) (hexp : maxTs s.lastRecordedAt now < exp) :
    ∃ s', step s now (.acquireClaim r.nodeId holder exp cid) = .ok (s.lastEventId + 1, s') :=
  unclaimedNodes_claimable s allOf noneOf t now defaultLimit r holder exp cid ht
    (ready_subset_unclaimed s allOf noneOf dependsOn doneKind t limit hlim r hr) hfresh hexp

theorem parseFlagList_nil (raw : RawFlags) : parseFlagList [] raw = some raw :=
  rfl

theorem parseNode_ready_names (pos flags : List String) (raw0 : RawFlags) (cmd : CliCmd)
    (h : parseNode "ready" pos flags raw0 = some cmd) :
    cmd.spaceName = "node" ∧ cmd.actionName = "ready" := by
  unfold parseNode at h
  cases hf : parseFlagList flags raw0 with
  | none =>
    simp [hf] at h
  | some raw =>
    simp [hf] at h
    by_cases hpos : pos = []
    · subst hpos
      by_cases hok : nodeReadyFlagsOk raw = true
      · simp [hok] at h
        cases h
        simp [CliCmd.spaceName, CliCmd.actionName]
      · simp [hok] at h
    · simp [hpos] at h

theorem ready_alias_equiv (flags : List String) :
    parseMain ("ready" :: flags) = parseMain ("node" :: "ready" :: flags) := by
  have h1 : takeGlobalTokens ("ready" :: flags) = ([], "ready" :: flags) := by
    unfold takeGlobalTokens splitEqFlag isGlobalName
    simp
  have h2 : takeGlobalTokens ("node" :: "ready" :: flags) = ([], "node" :: "ready" :: flags) := by
    unfold takeGlobalTokens splitEqFlag isGlobalName
    simp
  unfold parseMain
  rw [h1, h2]
  simp [parseFlagList]
  cases hp : parseNode "ready" (takePositionals flags).1 (takePositionals flags).2 emptyRaw with
  | none =>
    simp [parseCommand, parsedFor, hp]
  | some cmd =>
    have hn := parseNode_ready_names _ _ _ _ hp
    simp [parseCommand, parsedFor, hp, hn]

theorem nodeBlocked_doneKind_mono (s : GraphState) (dependsOn doneKind doneKind' : List Kind)
    (nid : NodeId) (hsub : ∀ k, k ∈ doneKind → k ∈ doneKind')
    (hb : nodeBlocked s dependsOn doneKind nid = false) :
    nodeBlocked s dependsOn doneKind' nid = false := by
  simp [nodeBlocked, List.any_eq_false] at hb ⊢
  intro e he hsrc hk
  have := hb e he hsrc hk
  simp [dstDone, List.any_eq_true] at this ⊢
  rcases this with ⟨k, hk', hc⟩
  exact ⟨k, hsub k hk', hc⟩

theorem ready_doneKind_mono (s : GraphState) (allOf noneOf dependsOn doneKind doneKind' : List Kind)
    (now : Timestamp) (hsub : ∀ k, k ∈ doneKind → k ∈ doneKind') (r : NodeRow)
    (h : r ∈ readyNodes s allOf noneOf dependsOn doneKind now defaultLimit) :
    r ∈ readyNodes s allOf noneOf dependsOn doneKind' now defaultLimit := by
  by_cases hempty : dependsOn = []
  · subst hempty
    simpa [readyNodes] using h
  · have hmemr :=
      (mem_readyNodes_nonempty s allOf noneOf dependsOn doneKind now defaultLimit hempty r).mp h
    have hmem := List.mem_of_mem_take hmemr.2
    have hids := (mem_readyIds s allOf noneOf dependsOn doneKind now r.nodeId).mp hmem
    have hb' := nodeBlocked_doneKind_mono s dependsOn doneKind doneKind' r.nodeId hsub hids.2
    have hready : r.nodeId ∈ readyIds s allOf noneOf dependsOn doneKind' now :=
      (mem_readyIds s allOf noneOf dependsOn doneKind' now r.nodeId).mpr ⟨hids.1, hb'⟩
    have hlen : (readyIds s allOf noneOf dependsOn doneKind' now).length ≤ defaultLimit := by
      have hf := List.length_filter_le (fun nid => !nodeBlocked s dependsOn doneKind' nid)
        (distinctIds ((s.unclaimedNodes allOf noneOf now defaultLimit).map (·.nodeId)))
      exact Nat.le_trans hf (unclaimedNodes_limit_count s allOf noneOf now defaultLimit)
    exact (mem_readyNodes_nonempty s allOf noneOf dependsOn doneKind' now defaultLimit hempty r).mpr
      ⟨hmemr.1, by rw [List.take_of_length_le hlen]; exact hready⟩

theorem ready_ids_weaken (s : GraphState) (allOf noneOf _dependsOn _doneKind : List Kind)
    (now : Timestamp) (blocked blocked' : NodeId → Bool)
    (himp : ∀ nid, blocked nid = false → blocked' nid = false) (nid : NodeId)
    (h : nid ∈ (distinctIds ((s.unclaimedNodes allOf noneOf now defaultLimit).map (·.nodeId))).filter
      fun id => !blocked id) :
    nid ∈ (distinctIds ((s.unclaimedNodes allOf noneOf now defaultLimit).map (·.nodeId))).filter
      fun id => !blocked' id := by
  have hf := List.mem_filter.mp h
  refine List.mem_filter.mpr ⟨hf.1, ?_⟩
  have hb : blocked nid = false := by
    simpa using hf.2
  simp [himp nid hb]
theorem groupNodeRows_ids (rows : List NodeRow) :
    (groupNodeRows rows).map (·.1) = distinctIds (rows.map (·.nodeId)) := by
  simp [groupNodeRows, List.map_map]
  induction distinctIds (rows.map (·.nodeId)) with
  | nil =>
    rfl
  | cons x xs ih =>
    simp [ih]

theorem groupNodeRows_group (rows : List NodeRow) (nid : NodeId) (rs : List NodeRow)
    (h : (nid, rs) ∈ groupNodeRows rows) :
    rs = rows.filter fun r => r.nodeId == nid := by
  unfold groupNodeRows at h
  obtain ⟨id, hid, heq⟩ := List.mem_map.mp h
  cases heq
  rfl

theorem groupNodeRows_flatten_mem (rows : List NodeRow) (row : NodeRow) :
    row ∈ (groupNodeRows rows).flatMap (·.2) ↔ row ∈ rows := by
  constructor
  · intro h
    obtain ⟨p, hp, hr⟩ := List.mem_flatMap.mp h
    have hgrp := groupNodeRows_group rows p.1 p.2 hp
    exact (List.mem_filter.mp (hgrp ▸ hr)).1
  · intro h
    have hid : row.nodeId ∈ distinctIds (rows.map (·.nodeId)) :=
      (mem_distinctIds_cli _ _).mpr (List.mem_map.mpr ⟨row, h, rfl⟩)
    refine List.mem_flatMap.mpr ⟨(row.nodeId, rows.filter fun r => r.nodeId == row.nodeId), ?_, ?_⟩
    · unfold groupNodeRows
      exact List.mem_map.mpr ⟨row.nodeId, hid, rfl⟩
    · simp [h]

end FlygraphCliSpec
