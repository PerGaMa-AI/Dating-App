//  Services/Onboarding/PayloadBuilder.swift
//  AIDatingApp
//
//  規則：
//  - step.writeTo 若包含 .mapping(from: "answers")         → {"answers": userValue}
//  - step.writeTo 若包含 .mapping(from: "answers.someKey")  → {"answers": {"someKey": userValue}}
//  - step.writeTo 若包含 .path("profile.age")               → {"profile": {"age": userValue}}
//  - 可多條規則，結果會「深度合併」在同一個 payload 內
//  - 若沒任何規則命中 → 回退 {"<step.id>": userValue}
//  - userValue 會先 normalize 成可序列化類型（String / Int / Double / Bool / Array / Dict），其餘型別將轉為 String 描述
//
//  依賴：StepDef.writeTo 為可選的規則陣列，元素型別如：
//      enum WriteRule { case mapping(WriteMapping), path(String) }
//      struct WriteMapping { let from: String /* e.g. "answers" or "answers.nickname" */ }
//  ※ 這兩個型別應定義在你的 OnboardingModels.swift；此檔僅使用，不重複定義。

import Foundation

/// 將 UI 收到的值依 writeTo 規則包裝出 payload（讓 UI 不用知道後端 key 名稱）。
/// - 會同時處理 .mapping 與 .path，支援多條規則，並將結果深度合併。
func buildAnswersPayload(for step: StepDef, userValue: Any) -> [String: Any] {
  var payload: [String: Any] = [:]
  let value = normalize(userValue)
  var wrote = false

  if let rules = step.writeTo, !rules.isEmpty {
    for r in rules {
      switch r {
      case .mapping(let m):
        let from = m.from
        if from == "answers" {
          // 直接整個 answers 指向 value
          deepMerge(into: &payload, with: ["answers": value])
          wrote = true
        } else if from.hasPrefix("answers.") {
          // answers.xxx → {"answers": {"xxx": value}}
          let key = String(from.dropFirst("answers.".count))
          deepMerge(into: &payload, with: ["answers": [key: value]])
          wrote = true
        }
        // 其他 mapping 規則如未定義，先忽略（保持向前相容）
      case .path(let path):
        // 任意 dot-path
        set(into: &payload, at: path, to: value)
        wrote = true
      }
    }
  }

  // 若沒有任何規則命中，退回用 step.id 作為 key
  if !wrote {
    payload[step.id] = value
  }
  return payload
}

// MARK: - Helpers

/// 讓常見類型可直接序列化；不支援的型別先以字串落地，避免 Firestore/JSON 序列化炸掉。
private func normalize(_ value: Any) -> Any {
  switch value {
  case let v as String: return v
  case let v as Int: return v
  case let v as Double: return v
  case let v as Bool: return v
  case let v as [Any]: return v.map { normalize($0) }
  case let v as [String: Any]:
    var out: [String: Any] = [:]
    for (k, vv) in v { out[k] = normalize(vv) }
    return out
  default:
    return String(describing: value)
  }
}

/// 用 dot path 寫入巢狀字典（例如 "profile.age"）
private func set(into dict: inout [String: Any], at path: String, to value: Any) {
  var parts = path.split(separator: ".").map(String.init)
  guard let head = parts.first else { return }
  if parts.count == 1 {
    dict[head] = value
    return
  }
  parts.removeFirst()
  var child = dict[head] as? [String: Any] ?? [:]
  set(into: &child, at: parts.joined(separator: "."), to: value)
  dict[head] = child
}

/// 對兩個字典做「深度合併」：若同 key 皆為字典 → 遞迴合併；否則以 `rhs` 覆蓋 `lhs`
private func deepMerge(into lhs: inout [String: Any], with rhs: [String: Any]) {
  for (k, rv) in rhs {
    if var ldict = lhs[k] as? [String: Any], let rdict = rv as? [String: Any] {
      deepMerge(into: &ldict, with: rdict)
      lhs[k] = ldict
    } else {
      lhs[k] = rv
    }
  }
}

