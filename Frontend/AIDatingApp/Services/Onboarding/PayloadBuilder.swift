//  PayloadBuilder.swift
//  AIDatingApp

import Foundation

/// 將 UI 收到的值依 writeTo 規則包裝出 payload（讓 UI 不用知道 key 名稱）。
func buildAnswersPayload(for step: StepDef, userValue: Any) -> [String: Any] {
  if let rules = step.writeTo, !rules.isEmpty {
    for r in rules {
      switch r {
      case .mapping(let m):
        if m.from == "answers" {
          return ["answers": userValue]
        } else if m.from.hasPrefix("answers.") {
          let key = String(m.from.dropFirst("answers.".count))
          return ["answers": [key: userValue]]
        }
      case .path:
        continue
      }
    }
  }
  // 沒有 answers 規則時，回退用 step.id
  return [step.id: userValue]
}

