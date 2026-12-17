import Foundation

@testable import UngoonCore

// How rule types look in the shared vectors (see `VectorHarnessTests`). The Kotlin twin is `VectorCodec.kt`.

extension J {
  /// Stored state is read the way the app reads it, so private fields need no back door.
  fileprivate func decoded<T: Decodable>(_ type: T.Type, _ json: String) -> T? {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .millisecondsSince1970
    return try? decoder.decode(T.self, from: Data(json.utf8))
  }

  /// `[start, end]`; nil when a stored period of this length is refused.
  var asLock: LockPeriod? {
    decoded(LockPeriod.self, "{\"start\":\(asArr[0].asInt),\"end\":\(asArr[1].asInt)}")
  }
  var asSlot: ModuleSlot { ModuleSlot(rawValue: asStr)! }
  var asLevel: Level { Level(rawValue: asStr)! }
  var asKinds: Set<ModuleKind> { Set(asArr.map { ModuleKind(rawValue: $0.asStr)! }) }

  var asSchedule: Schedule {
    .windows(
      asArr.map { window in
        ScheduleWindow(
          weekdays: Set(window.arr("days").map { Weekday(rawValue: $0.asInt)! }),
          startMinute: window.int("from"), endMinute: window.int("to"))
      })
  }

  /// `targets` = `[tag, apps, categories, sites]`: two selections are the same when all four are. Left out:
  /// `[1, 3, 1, 0]`; tag 0 is an empty selection.
  var asModule: Module {
    let web = self["web"]
    let targets = self["targets"]?.asArr.map(\.asInt) ?? [1, 3, 1, 0]
    var module = Module(
      id: req("slot").asSlot, isEnabled: self["on"]?.asBool ?? true, level: self["level"]?.asLevel,
      schedule: self["windows"]?.asSchedule ?? .always,
      targets: targets[0] == 0
        ? .empty
        : ShieldTargetSet(
          opaque: Data([UInt8(targets[0])]),
          counts: TargetCounts(
            applications: targets[1], categories: targets[2], webDomains: targets[3])),
      webFilter: web.map {
        WebFilterSetting(
          adultFilter: $0.flag("adult"), gamblingList: $0.flag("gambling"),
          customDomains: Set(($0["own"]?.asArr ?? []).map(\.asStr)))
      } ?? .off,
      lockPeriod: self["lock"]?.asLock, customLabel: self["label"]?.asStr)
    if let nudge = self["nudge"] {
      module.nudge = NudgeSettings(pauseSeconds: nudge.int("pause"), openCap: nudge.int("cap"))
    }
    if let commit = self["commit"] {
      module.commit = CommitSettings(
        allowanceMinutes: commit.int("allowance"), cooldownBaseSeconds: commit.int("base"),
        cooldownCapSeconds: commit.int("cap"))
    }
    return module
  }

  var asUsage: DayUsage {
    var usage = DayUsage(
      day: day("day"), level: req("strictest").asLevel, enabled: self["on"]?.asBool ?? true)
    usage.nudgeOpens = count("nudgeOpens")
    usage.nudgeCloses = count("nudgeCloses")
    usage.nudgeCapReached = flag("capReached")
    usage.commitOpens = count("commitOpens")
    usage.allowanceUsedMinutes = count("allowanceUsed")
    usage.commitExtensions = count("extensions")
    usage.lockdownBypasses = count("bypasses")
    usage.approvedUnlocks = count("approved")
    usage.authorizationRevoked = flag("revoked")
    return usage
  }

  var asGrant: UnlockGrant {
    let applied = self["applied"].map { ",\"appliedAt\":\($0.asInt)" } ?? ""
    return decoded(
      UnlockGrant.self,
      "{\"slot\":\"\(str("slot"))\",\"approvedAt\":\(int("approved")),\"minutes\":\(int("minutes"))\(applied)}"
    )!
  }

  private var storedRun: String {
    let since = self["since"].map { ",\"runningSince\":\($0.asInt)" } ?? ""
    let left = self["left"].map { ",\"leftAt\":\($0.asInt)" } ?? ""
    let waited = Double(count("waited")) / 1000
    return
      "{\"step\":\(int("step")),\"duration\":\(int("duration")),\"elapsedBeforeSegment\":\(waited)"
      + since + left + "}"
  }

  var asRuntime: ModuleRuntime {
    var fields = [
      "\"usage\":" + String(decoding: try! JSONEncoder().encode(asUsage), as: UTF8.self)
    ]
    if let until = self["session"] { fields.append("\"sessionUntil\":\(until.asInt)") }
    if let end = self["dayEnds"] { fields.append("\"dayEndsAt\":\(end.asInt)") }
    if let run = self["wait"] { fields.append("\"cooldown\":" + run.storedRun) }
    if let grant = self["grant"] {
      let encoder = JSONEncoder()
      encoder.dateEncodingStrategy = .millisecondsSince1970
      fields.append(
        "\"grant\":" + String(decoding: try! encoder.encode(grant.asGrant), as: UTF8.self))
    }
    return decoded(ModuleRuntime.self, "{" + fields.joined(separator: ",") + "}")!
  }

  /// `[slot, sent, status, kind]`
  var asRecord: UnlockRequestRecord {
    UnlockRequestRecord(
      slot: asArr[0].asSlot, requestedMinutes: 15, sentAt: asArr[1].asDate,
      status: UnlockRequestStatus(rawValue: asArr[2].asStr)!,
      kind: PartnerRequestKind(rawValue: asArr[3].asStr)!)
  }

  var asSummary: StreakSummary { StreakSummary(current: int("current"), best: int("best")) }

  /// `[day, outcome, detail?]`
  var asStreakDay: StreakDay {
    StreakDay(
      day: asArr[0].asDay, outcome: DayOutcome(rawValue: asArr[1].asStr)!,
      detail: asArr.dropFirst(2).first.map {
        DayDetail(
          extensions: $0.count("extensions"), approvedUnlocks: $0.count("approved"),
          protectionOff: $0.flag("off"))
      })
  }
}

private func nonZero(_ value: Int) -> J? { value == 0 ? nil : .int(value) }
private func ifTrue(_ value: Bool) -> J? { value ? true : nil }

extension J {
  init(_ module: Module) {
    var windows: J?
    if case .windows(let list) = module.schedule {
      windows = .arr(
        list.map { window in
          [
            "days": .arr(window.weekdays.sorted().map { .int($0.rawValue) }),
            "from": .int(window.startMinute), "to": .int(window.endMinute),
          ]
        })
    }
    let counts = module.targets.counts
    let tag = module.targets.opaque.first.map(Int.init) ?? 0
    let targets = [tag, counts.applications, counts.categories, counts.webDomains]
    let nudge = module.nudge
    let commit = module.commit
    let web = module.webFilter
    self = .of([
      "slot": .str(module.id.rawValue), "on": module.isEnabled ? nil : false,
      "level": .str(module.level.rawValue), "windows": windows,
      "targets": targets == [1, 3, 1, 0] ? nil : .arr(targets.map(J.int)),
      "web": web == .off
        ? nil
        : .of([
          "adult": ifTrue(web.adultFilter), "gambling": ifTrue(web.gamblingList),
          "own": web.customDomains.isEmpty ? nil : .arr(web.customDomains.sorted().map(J.str)),
        ]),
      "nudge": nudge == NudgeSettings()
        ? nil : ["pause": .int(nudge.pauseSeconds), "cap": .int(nudge.openCap)],
      "commit": commit == CommitSettings()
        ? nil
        : [
          "allowance": .int(commit.allowanceMinutes), "base": .int(commit.cooldownBaseSeconds),
          "cap": .int(commit.cooldownCapSeconds),
        ],
      "lock": module.lockPeriod.map { [$0.start.json, $0.end.json] },
      "label": module.customLabel.map(J.str),
    ])
  }

  init(_ usage: DayUsage) { self = .obj(Self.fields(usage)) }

  private static func fields(_ usage: DayUsage) -> [String: J] {
    let all = J.of([
      "day": usage.day.json, "strictest": .str(usage.strictestLevel.rawValue),
      "on": usage.wasEnabled ? nil : false, "nudgeOpens": nonZero(usage.nudgeOpens),
      "nudgeCloses": nonZero(usage.nudgeCloses), "capReached": ifTrue(usage.nudgeCapReached),
      "commitOpens": nonZero(usage.commitOpens),
      "allowanceUsed": nonZero(usage.allowanceUsedMinutes),
      "extensions": nonZero(usage.commitExtensions), "bypasses": nonZero(usage.lockdownBypasses),
      "approved": nonZero(usage.approvedUnlocks), "revoked": ifTrue(usage.authorizationRevoked),
    ])
    guard case .obj(let fields) = all else { return [:] }
    return fields
  }

  init(_ grant: UnlockGrant) {
    self = .of([
      "slot": .str(grant.slot.rawValue), "approved": grant.approvedAt.json,
      "minutes": .int(grant.minutes), "applied": grant.appliedAt?.json,
    ])
  }

  init(_ run: CooldownRun) {
    self = .of([
      "step": .int(run.step), "duration": .int(run.duration),
      "waited": nonZero(Int((run.elapsedBeforeSegment * 1000).rounded())),
      "since": run.runningSince?.json, "left": run.leftAt?.json,
    ])
  }

  init(_ runtime: ModuleRuntime) {
    var fields = Self.fields(runtime.usage)
    fields["session"] = runtime.sessionUntil?.json
    fields["dayEnds"] = runtime.dayEndsAt?.json
    fields["wait"] = runtime.cooldown.map(J.init)
    fields["grant"] = runtime.grant.map(J.init)
    self = .obj(fields)
  }

  init(_ summary: StreakSummary) {
    self = ["current": .int(summary.current), "best": .int(summary.best)]
  }

  init(_ day: StreakDay) {
    var fields: [J] = [day.day.json, .str(day.outcome.rawValue)]
    if let detail = day.detail {
      fields.append(
        .of([
          "extensions": nonZero(detail.extensions), "approved": nonZero(detail.approvedUnlocks),
          "off": ifTrue(detail.protectionOff),
        ]))
    }
    self = .arr(fields)
  }

  init(_ classification: ChangeClassification) {
    let codes = classification.weakenings.map { J.str($0.wireCode) }
    self = .of([
      "weaker": codes.isEmpty ? nil : .arr(codes), "stricter": ifTrue(classification.strengthens),
    ])
  }

  init(_ decision: UnlockDecision) {
    let fields: J =
      switch decision {
      case .open(let until, let reason):
        .of(["is": "open", "until": until?.json, "reason": .str(reason.rawValue)])
      case .pause(let seconds, let remaining):
        ["is": "pause", "seconds": .int(seconds), "opensLeft": .int(remaining)]
      case .dailyLimitReached: ["is": "dailyLimit"]
      case .cooldown(let seconds, let step, let allowance, _):
        [
          "is": "wait", "seconds": .int(seconds), "step": .int(step), "allowance": .int(allowance),
        ]
      case .reasonRequired(let minimum, let allowance, _):
        ["is": "reason", "minimum": .int(minimum), "allowance": .int(allowance)]
      case .lockedRequestPartner(let until): .of(["is": "askPartner", "until": until?.json])
      case .lockedNoPartner(let until): .of(["is": "locked", "until": until?.json])
      }
    guard case .obj(var object) = fields else { fatalError("unreachable") }
    object["canAsk"] = ifTrue(decision.canRequestPartner)
    self = .obj(object)
  }

  init(_ gate: ChangeGate) {
    self =
      switch gate {
      case .applyNow: ["is": "applyNow"]
      case .nudgePause(let seconds): ["is": "pause", "seconds": .int(seconds)]
      case .commitCooldown(let seconds, let minimum):
        ["is": "wait", "seconds": .int(seconds), "minimum": .int(minimum)]
      case .partnerApprovalOrDelay(let until): ["is": "askOrDelay", "until": until.json]
      case .delayOnly(let until): ["is": "delay", "until": until.json]
      case .rejected(let error): ["is": "rejected", "error": J(error)]
      }
  }

  init(_ phase: UnlockRequestPhase) {
    let fields: [String: J] =
      switch phase {
      case .waiting(let expiresAt): ["at": expiresAt.json]
      case .approved(let minutes, let applyBy): ["minutes": .int(minutes), "at": applyBy.json]
      case .active(let until, let minutes): ["minutes": .int(minutes), "at": until.json]
      case .ended(let at): ["at": at.json]
      case .approvalStale(let at): ["at": at.json]
      case .denied, .noAnswer, .withdrawn: [:]
      }
    self = .obj(
      fields.merging([
        "is": .str(phase.stateID),
        "over": .str(phase.isFinished ? "yes" : phase.isInFlight ? "inFlight" : "no"),
      ]) { old, _ in old })
  }

  /// The case name; a value it carries follows after a colon. No `default`, so a new error has to be added here.
  init(_ error: RuleError) {
    let text: String =
      switch error {
      case .lockPeriodTooShort: "lockPeriodTooShort"
      case .lockPeriodTooLong: "lockPeriodTooLong"
      case .lockPeriodCannotBeShortened: "lockPeriodCannotBeShortened"
      case .lockPeriodNotActive: "lockPeriodNotActive"
      case .lockPeriodActive(let until): "lockPeriodActive:\(until.json.asInt)"
      case .lockPeriodMustStartNow: "lockPeriodMustStartNow"
      case .lockPeriodChangeNotAnExtension: "lockPeriodChangeNotAnExtension"
      case .invalidLockPeriod: "invalidLockPeriod"
      case .moduleIdentityChanged: "moduleIdentityChanged"
      case .lockdownWithoutPartnerNeedsLockPeriod: "lockdownWithoutPartnerNeedsLockPeriod"
      case .invalidSchedule: "invalidSchedule"
      case .invalidAllowance: "invalidAllowance"
      case .invalidOpenCap: "invalidOpenCap"
      case .invalidPause: "invalidPause"
      case .invalidCooldown: "invalidCooldown"
      case .invalidCustomLabel: "invalidCustomLabel"
      case .customLabelOnPresetModule: "customLabelOnPresetModule"
      case .invalidDomain: "invalidDomain"
      case .tooManyWebFilterDomains: "tooManyWebFilterDomains"
      case .tokenLimitExceeded(let excess):
        "tokenLimitExceeded:"
          + [TokenType.applications, .categories, .webDomains].map { String(excess[$0] ?? 0) }
          .joined(separator: ",")
      case .notAllowedNow: "notAllowedNow"
      case .dailyOpenCapReached: "dailyOpenCapReached"
      case .cooldownNotFinished(let seconds): "cooldownNotFinished:\(seconds)"
      case .cooldownNotStarted: "cooldownNotStarted"
      case .reasonTooShort(let minimum): "reasonTooShort:\(minimum)"
      case .noPartner: "noPartner"
      case .invalidUnlockDuration: "invalidUnlockDuration"
      case .unlockRequestDailyLimitReached: "unlockRequestDailyLimitReached"
      case .unlockRequestTooSoon(let retryAt): "unlockRequestTooSoon:\(retryAt.json.asInt)"
      case .approvalExpiredUnused: "approvalExpiredUnused"
      case .approvalAlreadyApplied: "approvalAlreadyApplied"
      case .approvalTimeInFuture: "approvalTimeInFuture"
      case .grantForOtherModule: "grantForOtherModule"
      case .noPendingChange: "noPendingChange"
      case .notAWeakening: "notAWeakening"
      case .pendingChangeOutdated: "pendingChangeOutdated"
      case .invalidClientVersion: "invalidClientVersion"
      case .invalidStreakCount: "invalidStreakCount"
      case .invalidPayloadCount: "invalidPayloadCount"
      case .levelNotLowered: "levelNotLowered"
      }
    self = .str(text)
  }

  init(_ refusal: SquadRefusal) {
    let text: String =
      switch refusal {
      case .alreadyInSquad: "alreadyInSquad"
      case .squadFull: "squadFull"
      case .tooManyOpenInvites: "tooManyOpenInvites"
      case .notAMember: "notAMember"
      case .notOwner: "notOwner"
      case .cannotRemoveSelf: "cannotRemoveSelf"
      case .cannotCheerSelf: "cannotCheerSelf"
      case .cheerAlreadySentToday: "cheerAlreadySentToday"
      case .squadCheerLimitReached: "squadCheerLimitReached"
      case .weekNotAccepted: "weekNotAccepted"
      }
    self = .str(text)
  }

  /// The answer of a rule that can refuse: its value, or `{"error": …}`.
  static func attempt(_ body: () throws -> J) -> J {
    do { return try body() } catch let error as RuleError {
      return ["error": J(error)]
    } catch let error as SquadRefusal {
      return ["error": J(error)]
    } catch { fatalError("\(error)") }
  }
}
